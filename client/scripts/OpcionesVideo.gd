extends Node

# ============================================================
#  OPCIONES DE VIDEO (F9)
#
#  Las tipicas de un juego para probar rendimiento: vsync, limite de fps,
#  escalado (bilineal, FSR 1, FSR 2.2) con resolucion dinamica, suavizado,
#  sombras, efectos de pantalla, nubes y detalle de mallas. Con perfiles
#  (Bajo, Medio = de serie, Alto, Ultra) y un contador de fps.
#
#  Se guardan en user://video.cfg y se aplican al arrancar. La resolucion
#  dinamica y el SSAO los mueve SsaoSegunSitio.gd leyendo de aqui.
#
#  Los bancos (FOTOS, ESCALA_FIJA, CALIDAD_ALTA o SSAO_SIEMPRE en el
#  entorno) NO leen el archivo: miden siempre con los valores de serie.
# ============================================================

const AJUSTES := "user://video.cfg"
const CAMARA := preload("res://scripts/CameraOrbit.gd")

# --- Lo que leen otros scripts ---
static var res_dinamica := true
static var objetivo_fps := 60
static var escala_max := 1.0
static var escala_min := 0.65
static var ssao_modo := "auto"        # auto (solo interiores), siempre, nunca
static var pasos_nubes := 20


## GPU (ms) por encima de la cual la resolucion dinamica baja la escala, y
## por debajo de la cual la sube. Con 60 fps: 15,5 y 12,4 (los de siempre).
static func gpu_alto() -> float:
	return 1000.0 / float(objetivo_fps) * 0.93


static func gpu_bajo() -> float:
	return gpu_alto() * 0.8


# --- Valores (claves del archivo) ---
var v := {}
var _serie := {}
var _main: Node
var _env: Environment
var _bancos := false

var _panel: CanvasLayer
var _caja: PanelContainer
var _mandos := {}
var _contador: Label
var _t_contador := 0.0
var _raton_antes := Input.MOUSE_MODE_CAPTURED

const VSYNC := ["Desactivada", "Activada", "Adaptativa", "Triple búfer (mailbox)"]
const LIMITES := [0, 30, 60, 90, 120, 144, 165, 240]
const OBJETIVOS := [30, 45, 60, 75, 90, 120, 144]
const ESCALADOS := ["Bilineal", "AMD FSR 1.0", "AMD FSR 2.2"]
const MSAA := ["Desactivado", "2x", "4x", "8x"]
const AA_PANTALLA := ["Ninguno", "FXAA", "SMAA"]
const ANISO := ["Desactivado", "2x", "4x", "8x", "16x"]
const ATLAS := [1024, 2048, 4096, 8192]
const SUAVES := ["Duras", "Muy baja", "Baja", "Media", "Alta", "Ultra"]
const SSAO_MODOS := ["auto", "siempre", "nunca"]
const SSAO_NOMBRES := ["Solo en interiores", "Siempre", "Nunca"]

const PERFILES := {
	"Bajo": {"escalado": 1, "escala": 0.8, "res_dinamica": true, "escala_min": 0.5,
		"msaa": 0, "aa_pantalla": 1, "taa": false, "aniso": 1,
		"sombras": true, "sombra_dist": 120.0, "sombra_atlas": 1, "sombra_suave": 1,
		"ssao": 2, "ssil": false, "ssr": false, "glow": true, "niebla_vol": false,
		"nubes": 12, "lod": 2.0},
	"Alto": {"escalado": 2, "escala": 1.0, "res_dinamica": true, "escala_min": 0.75,
		"msaa": 0, "aa_pantalla": 0, "taa": false, "aniso": 3,
		"sombras": true, "sombra_dist": 400.0, "sombra_atlas": 2, "sombra_suave": 3,
		"ssao": 0, "ssil": false, "ssr": false, "glow": true, "niebla_vol": true,
		"nubes": 32, "lod": 1.0},
	"Ultra": {"escalado": 0, "escala": 1.0, "res_dinamica": false, "escala_min": 1.0,
		"msaa": 2, "aa_pantalla": 1, "taa": false, "aniso": 4,
		"sombras": true, "sombra_dist": 600.0, "sombra_atlas": 3, "sombra_suave": 4,
		"ssao": 1, "ssil": false, "ssr": false, "glow": true, "niebla_vol": true,
		"nubes": 48, "lod": 0.75},
}


func setup(main: Node, env: Environment) -> void:
	_main = main
	_env = env
	_bancos = OS.get_environment("FOTOS") != "" or OS.get_environment("ESCALA_FIJA") != "" \
		or OS.get_environment("CALIDAD_ALTA") == "1" or OS.get_environment("SSAO_SIEMPRE") == "1"
	_lee_serie()
	v = _serie.duplicate()
	if not _bancos:
		_carga()
		_aplica_todo()
	_aplica_interfaz()
	_monta_panel()
	_monta_contador()


# Lo de serie sale de como arranca el juego (project.godot, Main.tscn), no de
# numeros copiados aqui: si cambia alli, "Medio" sigue siendo lo de serie.
func _lee_serie() -> void:
	var vp := _main.get_viewport()
	var sol := _sol()
	_serie = {
		"vsync": DisplayServer.window_get_vsync_mode(),
		"limite": Engine.max_fps,
		"escalado": int(vp.scaling_3d_mode),
		"escala": 1.0,
		"res_dinamica": true,
		"objetivo": 60,
		"escala_min": 0.65,
		"nitidez": 0.2,
		"msaa": int(vp.msaa_3d),
		"aa_pantalla": int(vp.screen_space_aa),
		"taa": vp.use_taa,
		"debanding": vp.use_debanding,
		"aniso": int(vp.anisotropic_filtering_level),
		"sombras": sol.shadow_enabled if sol else true,
		"sombra_dist": sol.directional_shadow_max_distance if sol else 200.0,
		"sombra_atlas": maxi(0, ATLAS.find(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096)))),
		"sombra_suave": int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)),
		"ssao": 0,
		"ssil": _env.ssil_enabled if _env else false,
		"ssr": _env.ssr_enabled if _env else false,
		"glow": _env.glow_enabled if _env else true,
		"niebla_vol": _env.volumetric_fog_enabled if _env else false,
		"nubes": 20,
		"lod": float(ProjectSettings.get_setting("rendering/mesh_lod/lod_change/threshold_pixels", 1.0)),
		"contador": false,
		"escala_ui": 1.0,
		"fov_cabina": 82.0,
	}


func _sol() -> DirectionalLight3D:
	for l in _main.find_children("*", "DirectionalLight3D", true, false):
		if (l as DirectionalLight3D).shadow_enabled:
			return l
	var todas := _main.find_children("*", "DirectionalLight3D", true, false)
	return todas[0] if todas.size() > 0 else null


# ------------------------------------------------------------
#  Aplicar
# ------------------------------------------------------------

func _aplica_todo() -> void:
	var vp := _main.get_viewport()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(int(v["vsync"]))
	Engine.max_fps = int(v["limite"])

	vp.scaling_3d_mode = int(v["escalado"])
	vp.fsr_sharpness = float(v["nitidez"])
	res_dinamica = bool(v["res_dinamica"])
	objetivo_fps = int(v["objetivo"])
	escala_max = float(v["escala"])
	escala_min = minf(float(v["escala_min"]), escala_max)
	# Sin resolucion dinamica, la escala es fija; con ella, SsaoSegunSitio la
	# mueve entre escala_min y escala_max.
	if not res_dinamica or vp.scaling_3d_scale > escala_max or vp.scaling_3d_scale < escala_min:
		vp.scaling_3d_scale = escala_max

	vp.msaa_3d = int(v["msaa"])
	vp.screen_space_aa = int(v["aa_pantalla"])
	vp.use_taa = bool(v["taa"])
	vp.use_debanding = bool(v["debanding"])
	vp.anisotropic_filtering_level = int(v["aniso"])
	vp.mesh_lod_threshold = float(v["lod"])

	for l in _main.find_children("*", "DirectionalLight3D", true, false):
		var dl := l as DirectionalLight3D
		if dl.has_meta("sombra_de_serie") or dl.shadow_enabled:
			dl.set_meta("sombra_de_serie", true)
			dl.shadow_enabled = bool(v["sombras"])
			dl.directional_shadow_max_distance = float(v["sombra_dist"])
	RenderingServer.directional_shadow_atlas_set_size(int(ATLAS[int(v["sombra_atlas"])]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(v["sombra_suave"]))
	RenderingServer.positional_soft_shadow_filter_set_quality(int(v["sombra_suave"]))

	ssao_modo = SSAO_MODOS[int(v["ssao"])]
	if _env:
		_env.ssil_enabled = bool(v["ssil"])
		_env.ssr_enabled = bool(v["ssr"])
		_env.glow_enabled = bool(v["glow"])
		_env.volumetric_fog_enabled = bool(v["niebla_vol"])

	pasos_nubes = int(v["nubes"])
	_aplica_nubes()
	if _contador:
		_contador.visible = bool(v["contador"])
	if bool(v["contador"]) or res_dinamica:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	_aplica_interfaz()


# Tamaño de la interfaz y campo de vision en cabina: van tambien en los
# bancos (con los de serie) porque cambian el encuadre de las fotos.
func _aplica_interfaz() -> void:
	# project.godot escala la interfaz con la ventana (canvas_items sobre
	# 1920x1080); esto la agranda o la achica encima.
	get_tree().root.content_scale_factor = float(v.get("escala_ui", 1.0))
	CAMARA.fov_cabina = float(v.get("fov_cabina", 82.0))


# Las nubes de cada planeta ya creado (las nuevas leen pasos_nubes al nacer).
func _aplica_nubes() -> void:
	var sh := load("res://shaders/planet_clouds_vol.gdshader")
	for mi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).material_override as ShaderMaterial
		if m and m.shader == sh:
			m.set_shader_parameter("steps", pasos_nubes)


func _pon(clave: String, valor) -> void:
	v[clave] = valor
	_aplica_todo()
	_guarda()


# ------------------------------------------------------------
#  Panel
# ------------------------------------------------------------

func _monta_panel() -> void:
	_panel = CanvasLayer.new()
	UIStyle.modal(_panel)
	_panel.layer = 91
	add_child(_panel)

	_caja = PanelContainer.new()
	_caja.theme = UIStyle.build_theme()
	_caja.position = Vector2(330, 60)
	_panel.add_child(_caja)

	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 12)
	_caja.add_child(margen)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margen.add_child(col)

	var titulo := Label.new()
	titulo.text = "Opciones de vídeo"
	col.add_child(UIStyle.cabecera(titulo, "video"))

	# Perfiles
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	col.add_child(fila)
	var lp := Label.new()
	lp.text = "Perfil:"
	fila.add_child(lp)
	for nombre in ["Bajo", "Medio", "Alto", "Ultra"]:
		var b := Button.new()
		b.text = "Medio (de serie)" if nombre == "Medio" else nombre
		b.pressed.connect(_perfil.bind(nombre))
		fila.add_child(b)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(560, 520)
	col.add_child(scroll)
	var rejilla := GridContainer.new()
	rejilla.columns = 2
	rejilla.add_theme_constant_override("h_separation", 14)
	rejilla.add_theme_constant_override("v_separation", 5)
	rejilla.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rejilla)

	_seccion(rejilla, "IDIOMA")
	_idioma(rejilla)
	_seccion(rejilla, "PANTALLA")
	_lista(rejilla, "vsync", "Sincronización vertical (vsync)", VSYNC)
	_lista(rejilla, "limite", "Límite de fps", LIMITES.map(func(x): return "Sin límite" if x == 0 else str(x)), LIMITES)
	_casilla(rejilla, "contador", "Contador de fps en pantalla")
	_deslizador(rejilla, "escala_ui", "Tamaño de la interfaz", 0.75, 1.5, 0.05, true)
	_deslizador(rejilla, "fov_cabina", "Campo de visión en cabina (°)", 65.0, 95.0, 1.0, false)

	_seccion(rejilla, "ESCALADO")
	_lista(rejilla, "escalado", "Escalado 3D", ESCALADOS)
	_deslizador(rejilla, "escala", "Resolución 3D (máxima)", 0.33, 1.0, 0.01, true)
	_casilla(rejilla, "res_dinamica", "Resolución dinámica")
	_lista(rejilla, "objetivo", "  Objetivo de fps", OBJETIVOS.map(func(x): return str(x)), OBJETIVOS)
	_deslizador(rejilla, "escala_min", "  Resolución mínima", 0.33, 1.0, 0.01, true)
	_deslizador(rejilla, "nitidez", "Nitidez FSR (0 = máxima)", 0.0, 2.0, 0.05, false)

	_seccion(rejilla, "SUAVIZADO Y TEXTURAS")
	_lista(rejilla, "msaa", "MSAA", MSAA)
	_lista(rejilla, "aa_pantalla", "Suavizado de pantalla", AA_PANTALLA)
	_casilla(rejilla, "taa", "TAA (suavizado temporal)")
	_casilla(rejilla, "debanding", "Quitar bandas de color (debanding)")
	_lista(rejilla, "aniso", "Filtrado anisotrópico", ANISO)

	_seccion(rejilla, "SOMBRAS E ILUMINACIÓN")
	_casilla(rejilla, "sombras", "Sombras del sol")
	_deslizador(rejilla, "sombra_dist", "Distancia de sombras (m)", 50.0, 1000.0, 10.0, false)
	_lista(rejilla, "sombra_atlas", "Resolución de sombras", ATLAS.map(func(x): return str(x)))
	_lista(rejilla, "sombra_suave", "Suavizado de sombras", SUAVES)
	_lista(rejilla, "ssao", "Oclusión ambiental (SSAO)", SSAO_NOMBRES)
	_casilla(rejilla, "ssil", "Luz indirecta de pantalla (SSIL)")
	_casilla(rejilla, "ssr", "Reflejos de pantalla (SSR)")
	_casilla(rejilla, "glow", "Resplandor (bloom)")
	_casilla(rejilla, "niebla_vol", "Niebla volumétrica")

	_seccion(rejilla, "DETALLE")
	_deslizador(rejilla, "nubes", "Calidad de las nubes (pasos)", 8.0, 64.0, 1.0, false)
	_deslizador(rejilla, "lod", "Detalle de mallas (más = menos detalle)", 0.25, 4.0, 0.25, false)

	var pie := Label.new()
	pie.text = "Se guarda solo. Los cambios se ven al momento.   F9 o Esc para cerrar"
	pie.add_theme_color_override("font_color", Color(0.58, 0.68, 0.78))
	col.add_child(pie)

	_panel.visible = false
	_refresca()


# El idioma no va en video.cfg: lo guarda Idioma (user://idioma.cfg).
# Los nombres van sin traducir, cada uno en su idioma.
func _idioma(rejilla: GridContainer) -> void:
	var l := Label.new()
	l.text = "Idioma / Language"
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	rejilla.add_child(l)
	var o := OptionButton.new()
	o.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var codigos := Idioma.IDIOMAS.keys()
	for c in codigos:
		o.add_item(Idioma.IDIOMAS[c])
	o.selected = codigos.find(Idioma.actual)
	o.item_selected.connect(func(i: int): Idioma.pon(codigos[i]))
	rejilla.add_child(o)


func _seccion(rejilla: GridContainer, texto: String) -> void:
	var l := Label.new()
	l.text = texto
	l.add_theme_color_override("font_color", Color(0.42, 0.90, 1.00))
	rejilla.add_child(l)
	rejilla.add_child(Control.new())


func _etiqueta(rejilla: GridContainer, texto: String) -> void:
	var l := Label.new()
	l.text = texto
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rejilla.add_child(l)


func _lista(rejilla: GridContainer, clave: String, texto: String, nombres: Array, valores: Array = []) -> void:
	_etiqueta(rejilla, texto)
	var o := OptionButton.new()
	for n in nombres:
		o.add_item(str(n))
	o.custom_minimum_size = Vector2(220, 0)
	o.item_selected.connect(func(i: int):
		_pon(clave, valores[i] if not valores.is_empty() else i))
	rejilla.add_child(o)
	_mandos[clave] = [o, valores]


func _casilla(rejilla: GridContainer, clave: String, texto: String) -> void:
	_etiqueta(rejilla, texto)
	var c := CheckBox.new()
	c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	c.text = "Sí"
	c.toggled.connect(func(si: bool): c.text = "Sí" if si else "No")
	c.toggled.connect(func(si: bool): _pon(clave, si))
	rejilla.add_child(c)
	_mandos[clave] = [c, []]


func _deslizador(rejilla: GridContainer, clave: String, texto: String, mn: float, mx: float, paso: float, porcentaje: bool) -> void:
	_etiqueta(rejilla, texto)
	var h := HBoxContainer.new()
	var d := HSlider.new()
	d.min_value = mn
	d.max_value = mx
	d.step = paso
	d.custom_minimum_size = Vector2(160, 18)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var valor := Label.new()
	valor.custom_minimum_size = Vector2(56, 0)
	var texto_de := func(x: float) -> String:
		return (tr("%d %%") % roundi(x * 100.0)) if porcentaje else (str(int(x)) if paso >= 1.0 else tr("%.2f") % x)
	# Se aplica un momento despues del ultimo movimiento: arrastrando, cada
	# paso rehacia todo (sombras, nubes).
	d.value_changed.connect(func(x: float):
		valor.text = texto_de.call(x)
		_pendiente[clave] = int(x) if clave == "nubes" else x
		_t_pendiente = 0.3)
	h.add_child(d)
	h.add_child(valor)
	rejilla.add_child(h)
	_mandos[clave] = [d, [], valor, texto_de]


# Los mandos enseñan lo que hay en v.
func _refresca() -> void:
	for clave in _mandos:
		var m: Array = _mandos[clave]
		var x = v.get(clave)
		if m[0] is OptionButton:
			var valores: Array = m[1]
			var i: int = valores.find(x) if not valores.is_empty() else int(x)
			(m[0] as OptionButton).select(maxi(i, 0))
		elif m[0] is CheckBox:
			(m[0] as CheckBox).set_pressed_no_signal(bool(x))
			(m[0] as CheckBox).text = "Sí" if bool(x) else "No"
		elif m[0] is HSlider:
			(m[0] as HSlider).set_value_no_signal(float(x))
			(m[2] as Label).text = (m[3] as Callable).call(float(x))


func _perfil(nombre: String) -> void:
	var nuevo := _serie.duplicate()
	if PERFILES.has(nombre):
		nuevo.merge(PERFILES[nombre], true)
	# Lo que no es de calidad se queda como estaba.
	for clave in ["vsync", "limite", "contador", "objetivo"]:
		nuevo[clave] = v[clave]
	v = nuevo
	_aplica_todo()
	_guarda()
	_refresca()


# ------------------------------------------------------------
#  Contador de fps
# ------------------------------------------------------------

func _monta_contador() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 92
	add_child(capa)
	_contador = Label.new()
	_contador.add_theme_font_size_override("font_size", 14)
	_contador.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	_contador.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_contador.add_theme_constant_override("outline_size", 4)
	# Pegado a la derecha y creciendo hacia la izquierda: el texto cambia de ancho.
	_contador.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_contador.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_contador.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_contador.offset_right = -12.0
	_contador.offset_top = 6.0
	_contador.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa.add_child(_contador)
	_contador.visible = bool(v.get("contador", false))


var _pendiente := {}
var _t_pendiente := 0.0


func _process(delta: float) -> void:
	if not _pendiente.is_empty():
		_t_pendiente -= delta
		if _t_pendiente <= 0.0:
			v.merge(_pendiente, true)
			_pendiente.clear()
			_aplica_todo()
			_guarda()
	if _panel and _panel.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _contador == null or not _contador.visible:
		return
	_t_contador -= delta
	if _t_contador > 0.0:
		return
	_t_contador = 0.25
	var vp := _main.get_viewport()
	var rid := vp.get_viewport_rid()
	_contador.text = tr("%d fps  %.1f ms  GPU %.1f ms  CPU %.1f ms  res %d %%") % [
		Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second()),
		RenderingServer.viewport_get_measured_render_time_gpu(rid),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		roundi(vp.scaling_3d_scale * 100.0)]


# ------------------------------------------------------------
#  Abrir y cerrar
# ------------------------------------------------------------

func abierto() -> bool:
	return _panel != null and _panel.visible


func alterna() -> void:
	if abierto():
		_panel.visible = false
		Input.mouse_mode = _raton_antes
	else:
		_raton_antes = Input.mouse_mode
		_refresca()
		_panel.visible = true
		UIStyle.aparece(_caja)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_F9 or (ev.keycode == KEY_ESCAPE and abierto()):
		alterna()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------
#  Archivo
# ------------------------------------------------------------

func _guarda() -> void:
	if _bancos:
		return
	var cfg := ConfigFile.new()
	for clave in v:
		cfg.set_value("video", clave, v[clave])
	cfg.save(AJUSTES)


func _carga() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(AJUSTES) != OK:
		return
	for clave in _serie:
		if cfg.has_section_key("video", clave):
			v[clave] = cfg.get_value("video", clave)
