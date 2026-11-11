extends Control

# ============================================================
#  HUD DEL IFCS
#
#  Lo que un piloto necesita ver del sistema de vuelo (server/ifcs.js), al
#  estilo del casco de Star Citizen:
#
#    - MARCADOR DE TRAYECTORIA: hacia donde VA la nave, que no es hacia donde
#      apunta. La cruz pequeña es el morro; el circulo con alas, el vector de
#      velocidad. Separados es que la nave derrapa (o vuela de lado en
#      desacoplado).
#    - PANEL DE VUELO (abajo): velocidad con el tope del limitador y la
#      velocidad de crucero marcados; modo (PRECISION / SCM / NAV); acoplado
#      o DESACOPLADO; G-safe; crucero; nivelar; reserva de postcombustion;
#      fuerza G con su estres; y el empuje de cada eje de propulsores.
#    - LA FUERZA G EN LA VISTA: con G positivas sostenidas la vision se
#      cierra en gris (la sangre baja), con negativas se tiñe de rojo, y si el
#      piloto pierde el conocimiento, a negro.
#
#  Todo sale de la nave propia: de la PREDICCION si esta volando (responde en
#  el mismo fotograma) y del estado que manda el servidor si no. La
#  configuracion (modo, limitador...) siempre del servidor: es la verdad.
#
#  Pensado para que la cabina lo sustituya o lo duplique: los mismos datos
#  estan en ShipController._datos_avionica()["ifcs"].
# ============================================================

const COL := Color(0.45, 0.95, 0.9, 0.95)
const COL_TENUE := Color(0.45, 0.95, 0.9, 0.35)
const COL_AVISO := Color(1.0, 0.72, 0.25, 0.95)
const COL_PELIGRO := Color(1.0, 0.32, 0.25, 0.95)
const COL_FONDO := Color(0.02, 0.06, 0.07, 0.55)
const ANCHO := 520.0
const ALTO := 118.0

var main_node: Node = null
# Lo pone HudLimpio: el panel de vuelo aparece al tocar un mando y se va.
# Los marcadores (morro, trayectoria) y la vision de las G no se van nunca.
var panel_alfa := 1.0
var _panel_nodo: Control = null
var _args_panel: Array = []
# Donde dibujan _texto/_etiqueta/_dibuja_panel: este nodo o el del panel.
var _c: CanvasItem = self

var _vineta: ColorRect = null
var _mat_vineta: ShaderMaterial = null
var _fuente: Font = null
# El estres que se ve se suaviza un poco: la vision no se cierra a saltos.
var _estres_visto := 0.0
var _negro := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_nodo = Control.new()
	_panel_nodo.name = "PanelVuelo"
	_panel_nodo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_nodo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_panel_nodo)
	_panel_nodo.draw.connect(_pinta_panel)
	# Anclas Y margenes: con solo set_anchors_preset los margenes se quedan
	# como estaban (a cero) y el control mide 0 x 0 -el panel se dibujaba
	# fuera de la pantalla y la viñeta no se veia-.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fuente = ThemeDB.fallback_font
	_vineta = ColorRect.new()
	_vineta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vineta.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float cierre : hint_range(0.0, 1.0) = 0.0;
uniform float rojo : hint_range(0.0, 1.0) = 0.0;
uniform float negro : hint_range(0.0, 1.0) = 0.0;
// Antes del tunel el piloto pierde el COLOR (gray-out): la escena se apaga
// a gris y se emborrona. Con G negativas, al reves, se enrojece (red-out).
uniform float gris : hint_range(0.0, 1.0) = 0.0;
uniform float enrojece : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D pantalla : hint_screen_texture, filter_linear;
void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.6, 1.0);
	float r = length(d);
	// El tunel: cuanto mas estres, mas cerca del centro empieza a cerrarse.
	float borde = mix(1.2, 0.18, cierre);
	float a = smoothstep(borde - 0.35, borde, r) * cierre;
	vec3 col = mix(vec3(0.06), vec3(0.45, 0.0, 0.0), rojo);
	float total = clamp(a + negro, 0.0, 1.0);
	if (gris > 0.001 || enrojece > 0.001) {
		// La escena, desaturada y algo borrosa, debajo del tunel.
		vec2 px = SCREEN_PIXEL_SIZE * (1.0 + 5.0 * max(gris, enrojece));
		vec3 e = (texture(pantalla, SCREEN_UV).rgb * 2.0
			+ texture(pantalla, SCREEN_UV + vec2(px.x, 0.0)).rgb + texture(pantalla, SCREEN_UV - vec2(px.x, 0.0)).rgb
			+ texture(pantalla, SCREEN_UV + vec2(0.0, px.y)).rgb + texture(pantalla, SCREEN_UV - vec2(0.0, px.y)).rgb) / 6.0;
		float lum = dot(e, vec3(0.299, 0.587, 0.114));
		vec3 apagada = mix(e, vec3(lum) * 0.85, gris);
		apagada = mix(apagada, vec3(lum * 1.1, lum * 0.18, lum * 0.12) + vec3(0.12, 0.0, 0.0), enrojece * 0.75);
		vec3 fin = mix(apagada, col, a) * (1.0 - negro);
		COLOR = vec4(fin, 1.0);
	} else {
		COLOR = vec4(col * (1.0 - negro), total);
	}
}
"""
	_mat_vineta = ShaderMaterial.new()
	_mat_vineta.shader = sh
	_vineta.material = _mat_vineta
	add_child(_vineta)


func _nave() -> Node3D:
	if main_node == null:
		return null
	var n = main_node.get("local_ship_node")
	return n if n != null and is_instance_valid(n) else null


func _process(delta: float) -> void:
	var nave := _nave()
	var ver := nave != null and bool(nave.get("manual_flight")) and not bool(nave.get("is_on_foot")) \
		and not (nave.ifcs_estado as Dictionary).is_empty() and is_visible_in_tree()
	_vineta.visible = ver
	if not ver:
		queue_redraw()
		if is_instance_valid(_panel_nodo):
			_panel_nodo.queue_redraw()
		return
	var i: Dictionary = nave.ifcs_estado
	var p = nave.prediccion
	var estres := float(p.e.get("estres", 0.0)) if p.activa else float(i.get("estres", 0.0))
	var inconsciente := float(p.e.get("inconsciente", 0.0)) if p.activa else float(i.get("inconsciente", 0.0))
	var g_ver := float(p.t.get("gVer", 0.0)) if p.activa and p.t.has("gVer") else float(i.get("gVer", 0.0))
	_estres_visto = lerpf(_estres_visto, estres, clampf(delta * 4.0, 0.0, 1.0))
	_negro = lerpf(_negro, 1.0 if inconsciente > 0.0 else 0.0, clampf(delta * (1.5 if inconsciente > 0.0 else 0.8), 0.0, 1.0))
	_mat_vineta.set_shader_parameter("cierre", clampf(_estres_visto * 1.1, 0.0, 1.0))
	_mat_vineta.set_shader_parameter("rojo", 1.0 if g_ver < -1.0 else 0.0)
	# El gris llega ANTES que el tunel (a la mitad de estres ya se nota) y el
	# rojo solo con G negativas.
	var perdida := clampf((_estres_visto - 0.15) / 0.55, 0.0, 1.0)
	_mat_vineta.set_shader_parameter("gris", perdida if g_ver >= -1.0 else 0.0)
	_mat_vineta.set_shader_parameter("enrojece", perdida if g_ver < -1.0 else 0.0)
	_mat_vineta.set_shader_parameter("negro", _negro)
	queue_redraw()


func _draw() -> void:
	var nave := _nave()
	if nave == null:
		return
	if not bool(nave.get("is_on_foot")):
		_dibuja_ruta(nave)
		_dibuja_altimetro(nave)
	if not _vineta.visible:
		return
	var i: Dictionary = nave.ifcs_estado
	var p = nave.prediccion
	var t: Dictionary = p.t if p.activa and not p.t.is_empty() else i
	var e: Dictionary = p.e if p.activa else {}
	var vel: Vector3 = p.velocidad() if p.activa else Vector3(float(nave.get("current_speed")), 0, 0)
	var rapidez := vel.length() if p.activa else float(nave.get("current_speed"))
	_dibuja_marcadores(nave, vel)
	# El panel va en su propio nodo, para poder fundirlo entero sin tocar
	# los marcadores.
	_args_panel = [i, t, e, rapidez, {"c": float(nave.get("combustible")),
		"max": float(nave.get("combustible_max")), "repostando": str(nave.get("repostando")),
		"sin_boost": bool(nave.get("sin_boost"))}]
	if is_instance_valid(_panel_nodo):
		_panel_nodo.modulate.a = panel_alfa
		_panel_nodo.visible = panel_alfa > 0.01
		_panel_nodo.queue_redraw()
	# Aviso de PERDIDA: el casco ya no sostiene (parpadea, en el centro).
	if float(t.get("perdida", 0.0)) > 0.3 and float(t.get("vAire", 0.0)) > 3.0 and _negro < 0.5:
		var on := fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.3
		if on:
			var s2 := "PÉRDIDA · BAJA EL MORRO"
			var tam2 := _fuente.get_string_size(tr(s2), HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
			draw_string(_fuente, Vector2(size.x * 0.5 - tam2.x * 0.5, size.y * 0.30), tr(s2), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, COL_PELIGRO)
	if _negro > 0.5:
		var s := "PÉRDIDA DE CONOCIMIENTO"
		var tam := _fuente.get_string_size(tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
		draw_string(_fuente, size * 0.5 - Vector2(tam.x * 0.5, 0), tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.8, 0.8, 0.8, _negro))


# El morro y el vector de velocidad, proyectados con la camara activa.
func _dibuja_marcadores(nave: Node3D, vel: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var origen: Vector3 = nave.global_position
	var base: Basis = nave.prediccion.base_render() if nave.prediccion.activa else nave.global_transform.basis
	var morro := base.z.normalized()
	var p_morro := origen + morro * 2000.0
	if not cam.is_position_behind(p_morro):
		var c := cam.unproject_position(p_morro)
		draw_line(c + Vector2(-9, 0), c + Vector2(-3, 0), COL, 1.5)
		draw_line(c + Vector2(3, 0), c + Vector2(9, 0), COL, 1.5)
		draw_line(c + Vector2(0, -9), c + Vector2(0, -3), COL, 1.5)
	if vel.length() > 2.0:
		var p_vel := origen + vel.normalized() * 2000.0
		if not cam.is_position_behind(p_vel):
			var c := cam.unproject_position(p_vel)
			draw_arc(c, 8.0, 0.0, TAU, 20, COL, 1.5, true)
			draw_line(c + Vector2(-8, 0), c + Vector2(-17, 0), COL, 1.5)
			draw_line(c + Vector2(8, 0), c + Vector2(17, 0), COL, 1.5)
			draw_line(c + Vector2(0, -8), c + Vector2(0, -14), COL, 1.5)


func _texto(pos: Vector2, s: String, tam: int, col: Color) -> void:
	_c.draw_string(_fuente, pos, tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, col)


func _etiqueta(pos: Vector2, s: String, encendida: bool, col_on: Color = COL) -> float:
	var tam := _fuente.get_string_size(tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	var r := Rect2(pos - Vector2(4, 12), Vector2(tam.x + 8, 16))
	if encendida:
		_c.draw_rect(r, Color(col_on, 0.18))
	_c.draw_rect(r, col_on if encendida else COL_TENUE, false, 1.0)
	_texto(pos, s, 12, col_on if encendida else COL_TENUE)
	return r.size.x + 6.0


# El deposito (server/combustible.js), debajo de la reserva de postcombustion.
# Solo lo gastan el boost y el salto; en el mar se llena solo.
func _dibuja_combustible(d: Dictionary) -> void:
	var c := float(d.get("c", -1.0))
	if c < 0.0:
		return
	var m := maxf(1.0, float(d.get("max", 100.0)))
	var o := Vector2((size.x - ANCHO) * 0.5, size.y - ALTO - 92.0)
	# En la franja libre de abajo, bajo las dos filas de modos.
	var rc := Rect2(o + Vector2(92, 100), Vector2(200, 7))
	var k := clampf(c / m, 0.0, 1.0)
	var rep := str(d.get("repostando", ""))
	var col := COL_PELIGRO if k <= 0.2 else (COL_AVISO if c < 20.0 else COL)
	if rep != "":
		col = Color(0.45, 0.85, 1.0)
	_c.draw_rect(rc, COL_TENUE, false, 1.0)
	_c.draw_rect(Rect2(rc.position, Vector2(rc.size.x * k, rc.size.y)), col)
	# La marca de lo que cuesta un salto: por debajo, no se salta.
	var xs := rc.position.x + rc.size.x * clampf(20.0 / m, 0.0, 1.0)
	_c.draw_line(Vector2(xs, rc.position.y - 2), Vector2(xs, rc.end.y + 2), COL_TENUE, 1.0)
	var txt := tr("COMB. %d/%d") % [int(c), int(m)]
	if rep == "mar":
		txt += "  ▲ MAR"
	elif rep == "rasante":
		txt += "  ▲ COLECTOR"
	elif bool(d.get("sin_boost", false)):
		txt += "  SIN BOOST"
	_texto(Vector2(rc.end.x + 10, rc.end.y + 1), txt, 11, col if (rep != "" or k <= 0.2) else COL_TENUE)


func _dibuja_panel(i: Dictionary, t: Dictionary, e: Dictionary, rapidez: float) -> void:
	var o := Vector2((size.x - ANCHO) * 0.5, size.y - ALTO - 92.0)
	_c.draw_rect(Rect2(o, Vector2(ANCHO, ALTO)), COL_FONDO)
	_c.draw_rect(Rect2(o, Vector2(ANCHO, ALTO)), COL_TENUE, false, 1.0)

	# --- Velocidad: numero grande y barra con el tope y el crucero ---
	var tope := float(i.get("tope", 170.0))
	_texto(o + Vector2(14, 36), tr("%d") % int(round(rapidez)), 30, COL if rapidez <= tope + 2.0 else COL_AVISO)
	_texto(o + Vector2(14, 52), "m/s", 11, COL_TENUE)
	var barra := Rect2(o + Vector2(92, 16), Vector2(200, 12))
	_c.draw_rect(barra, COL_TENUE, false, 1.0)
	var escala := maxf(tope * 1.15, 1.0)
	_c.draw_rect(Rect2(barra.position, Vector2(barra.size.x * clampf(rapidez / escala, 0.0, 1.0), barra.size.y)), COL)
	var xt := barra.position.x + barra.size.x * clampf(tope / escala, 0.0, 1.0)
	_c.draw_line(Vector2(xt, barra.position.y - 4), Vector2(xt, barra.end.y + 4), COL_AVISO, 2.0)
	_texto(Vector2(xt - 14, barra.end.y + 16), tr("%d") % int(tope), 11, COL_AVISO)
	if bool(i.get("crucero", false)):
		var cv := float(e.get("cruceroVel", i.get("cruceroVel", 0.0)))
		var xc := barra.position.x + barra.size.x * clampf(cv / escala, 0.0, 1.0)
		_c.draw_line(Vector2(xc, barra.position.y - 4), Vector2(xc, barra.end.y + 4), Color(0.6, 0.8, 1.0), 2.0)

	# --- Modos ---
	var x := o.x + 92.0
	var y := o.y + 62.0
	var modo := str(i.get("modo", "scm"))
	for m in [["precision", "PRECISIÓN"], ["scm", "SCM"], ["nav", "NAV"]]:
		x += _etiqueta(Vector2(x, y), m[1], modo == m[0])
	x += 8.0
	var desac := bool(i.get("desacoplado", false))
	x += _etiqueta(Vector2(x, y), "DESACOPLADO" if desac else "ACOPLADO", true, COL_AVISO if desac else COL)
	x = o.x + 92.0
	y += 22.0
	x += _etiqueta(Vector2(x, y), "G-SAFE", bool(i.get("gsafe", true)), COL if bool(i.get("gsafe", true)) else COL_PELIGRO)
	x += _etiqueta(Vector2(x, y), "CRUCERO", bool(i.get("crucero", false)))
	x += _etiqueta(Vector2(x, y), "NIVELAR", bool(i.get("nivelar", false)))
	var asis := bool(i.get("asistido", false))
	x += _etiqueta(Vector2(x, y), "ASISTIDO" if asis else "REALISTA", true, COL if asis else COL_AVISO)
	if bool(t.get("boosting", false)):
		_etiqueta(Vector2(x, y), "POSTC.", true, COL_AVISO)

	# --- El aire: angulo de ataque, derrape y viento (encima del panel) ---
	if float(t.get("vAire", 0.0)) > 3.0 and t.has("alfa"):
		var perd := float(t.get("perdida", 0.0))
		var col_a := COL_PELIGRO if perd > 0.3 else (COL_AVISO if absf(float(t.get("alfa", 0.0))) > 11.0 else COL)
		var linea := tr("α %+.1f°   DERRAPE %+.1f°") % [float(t.get("alfa", 0.0)), float(t.get("beta", 0.0))]
		_texto(o + Vector2(14, -8), linea, 12, col_a)
		var v_ade := float(t.get("vientoAde", 0.0))
		var v_lat := float(t.get("vientoLat", 0.0))
		var vv := Vector2(v_lat, v_ade).length()
		if vv > 0.5:
			# Flecha: hacia donde SOPLA, vista desde arriba con el morro hacia arriba.
			var cf := o + Vector2(ANCHO - 120, -14)
			var dir := Vector2(v_lat, -v_ade).normalized()
			_c.draw_line(cf - dir * 8.0, cf + dir * 8.0, COL, 2.0)
			_c.draw_line(cf + dir * 8.0, cf + dir * 3.0 + dir.orthogonal() * 4.0, COL, 2.0)
			_c.draw_line(cf + dir * 8.0, cf + dir * 3.0 - dir.orthogonal() * 4.0, COL, 2.0)
			var raf := float(t.get("rafaga", 0.0))
			_texto(cf + Vector2(14, 5), tr("VIENTO %d m/s%s") % [int(round(vv)), (tr("  RACHAS ±%.0f") % raf) if raf >= 1.5 else ""], 11, COL_TENUE)

	# --- Hielo en el casco, efecto suelo y averias que tuercen la nave
	# (20/10/2026, ifcs.js HIELO_* / SUELO_* / AVERIA_*): una fila encima ---
	var avisos: Array = []
	var hielo := float(t.get("hielo", i.get("hielo", 0.0)))
	if hielo > 0.02:
		avisos.append([tr("HIELO %d %%") % int(round(hielo * 100.0)),
			COL_PELIGRO if hielo > 0.6 else (COL_AVISO if hielo > 0.25 else Color(0.6, 0.85, 1.0))])
	if float(t.get("suelo", 0.0)) > 0.05 and float(t.get("vAire", 0.0)) > 3.0:
		avisos.append(["EFECTO SUELO", COL_TENUE])
	var av_g := float(t.get("avGui", i.get("avGui", 0.0)))
	if absf(av_g) > 1.0:
		avisos.append([tr("EMPUJE TORCIDO ") + ("▶" if av_g > 0.0 else "◀"), COL_AVISO])
	var dn: Dictionary = i.get("danos", {}) if i.get("danos") is Dictionary else {}
	if float(dn.get("alaB", 1.0)) < 0.97:
		avisos.append(["BABOR TOCADO", COL_AVISO])
	if float(dn.get("alaE", 1.0)) < 0.97:
		avisos.append(["ESTRIBOR TOCADO", COL_AVISO])
	var xa := o.x + 14.0
	for a in avisos:
		_texto(Vector2(xa, o.y - 24.0), str(a[0]), 12, a[1])
		xa += _fuente.get_string_size(str(a[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 18.0

	# --- Reserva de postcombustion ---
	var boost := float(e.get("boost", i.get("boost", 1.0)))
	var rb := Rect2(o + Vector2(310, 16), Vector2(80, 8))
	_c.draw_rect(rb, COL_TENUE, false, 1.0)
	_c.draw_rect(Rect2(rb.position, Vector2(rb.size.x * clampf(boost, 0.0, 1.0), rb.size.y)), COL_AVISO if boost < 0.25 else COL)
	_texto(rb.position + Vector2(0, 22), "POSTC.", 10, COL_TENUE)

	# --- Fuerza G y estres ---
	var g_ver := float(t.get("gVer", 0.0))
	var g_tot := Vector3(float(t.get("gAde", 0.0)), float(t.get("gLat", 0.0)), g_ver).length()
	var estres := float(e.get("estres", i.get("estres", 0.0)))
	var col_g := COL if estres < 0.3 else (COL_AVISO if estres < 0.7 else COL_PELIGRO)
	_texto(o + Vector2(402, 26), tr("%.1f G") % g_tot, 16, col_g)
	var re := Rect2(o + Vector2(402, 34), Vector2(60, 6))
	_c.draw_rect(re, COL_TENUE, false, 1.0)
	_c.draw_rect(Rect2(re.position, Vector2(re.size.x * clampf(estres, 0.0, 1.0), re.size.y)), col_g)

	# --- Empuje por eje: una cruz con la barra de cada eje ---
	var c := o + Vector2(ANCHO - 34, 72)
	var ade := clampf(float(t.get("empAde", 0.0)), -1.0, 1.0)
	var lat := clampf(float(t.get("empLat", 0.0)), -1.0, 1.0)
	var ver := clampf(float(t.get("empVer", 0.0)), -1.0, 1.0)
	_c.draw_line(c + Vector2(-22, 0), c + Vector2(22, 0), COL_TENUE, 1.0)
	_c.draw_line(c + Vector2(0, -22), c + Vector2(0, 22), COL_TENUE, 1.0)
	_c.draw_line(c, c + Vector2(lat * 22.0, 0), COL, 4.0)
	_c.draw_line(c, c + Vector2(0, -ver * 22.0), COL, 4.0)
	_c.draw_rect(Rect2(c + Vector2(-34, 22 - absf(ade) * 44.0), Vector2(5, absf(ade) * 44.0)), COL if ade >= 0.0 else COL_AVISO)
	_texto(c + Vector2(-30, 38), "EMPUJE", 9, COL_TENUE)


func _pinta_panel() -> void:
	if _args_panel.size() < 4 or not _vineta.visible:
		return
	_c = _panel_nodo
	_dibuja_panel(_args_panel[0], _args_panel[1], _args_panel[2], _args_panel[3])
	if _args_panel.size() > 4:
		_dibuja_combustible(_args_panel[4])
	_c = self


# El destino marcado en la pantalla de DESTINOS: un rombo en su sitio con
# el nombre y la distancia, o una flecha en el borde si queda fuera.
func _dibuja_ruta(nave: Node3D) -> void:
	if main_node == null:
		return
	var p = main_node.get("ruta_pos")
	if not (p is Vector3) or not (p as Vector3).is_finite():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var dist: float = nave.global_position.distance_to(p)
	var txt := tr("%s  %s") % [str(main_node.get("ruta_nombre")), (tr("%.1f km") % (dist / 1000.0)) if dist >= 1000.0 else tr("%d m") % int(dist)]
	var col := Color(0.42, 0.95, 0.52, 0.95)
	var centro := size * 0.5
	var q: Vector2
	var dentro := false
	if not cam.is_position_behind(p):
		q = cam.unproject_position(p)
		dentro = Rect2(Vector2(40, 40), size - Vector2(80, 80)).has_point(q)
	if dentro:
		var r := 9.0
		draw_polyline(PackedVector2Array([q + Vector2(0, -r), q + Vector2(r, 0), q + Vector2(0, r), q + Vector2(-r, 0), q + Vector2(0, -r)]), col, 2.0, true)
		draw_string(_fuente, q + Vector2(14, 5), tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
		return
	# Fuera de la vista: flecha en el borde, hacia donde hay que girar.
	var local: Vector3 = cam.global_transform.affine_inverse() * (p as Vector3)
	var d := Vector2(local.x, -local.y)
	if d.length_squared() < 0.0001:
		d = Vector2(0, 1)
	d = d.normalized()
	var borde := centro + d * (minf(size.x, size.y) * 0.5 - 50.0)
	var a := d.angle()
	draw_colored_polygon(PackedVector2Array([borde + Vector2(14, 0).rotated(a), borde + Vector2(-8, 8).rotated(a),
		borde + Vector2(-8, -8).rotated(a)]), col)
	draw_string(_fuente, borde - d * 26.0 + Vector2(-40, 5), tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


# Altimetro de radar: la altura sobre el SUELO (no sobre el mar), abajo en el
# centro, solo cerca del suelo. Ambar por debajo de 60 m, rojo por debajo de
# 20 o si la IA calcula choque (AvisosVuelo.tiempo_choque).
func _dibuja_altimetro(nave: Node3D) -> void:
	if not bool(nave.get("is_in_atmosphere")) or bool(nave.get("is_landed")):
		return
	var alt := float(nave.get("altitude")) if nave.get("altitude") != null else 9999.0
	if alt > 400.0:
		return
	var avisos = nave.get_node_or_null("AvisosVuelo")
	var choque: float = float(avisos.tiempo_choque) if avisos != null else -1.0
	var col := COL
	if alt < 60.0:
		col = COL_AVISO
	if alt < 20.0 or (choque > 0.0 and choque < 6.0):
		col = COL_PELIGRO
	var txt := tr("ALT RADAR  %d m") % int(alt)
	if choque > 0.0:
		txt += tr("   TERRENO %.0f s") % choque
	var tam := _fuente.get_string_size(tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	var vp := get_viewport_rect().size
	_c = self
	# Sobre el marco de la pantalla central, no encima de TREN y POSAR.
	_texto(Vector2((vp.x - tam.x) * 0.5, vp.y * 0.735), txt, 16, col)

