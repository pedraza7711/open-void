extends Node

# ============================================================
#  HUD PROYECTADO EN EL CRISTAL
#
#  Lo que un caza proyecta en su visor, pero en la cupula de la Freelancer:
#  verde fosforo, enfocado al infinito, y solo donde hay vidrio.
#
#  COMO ESTA HECHO. El HUD se dibuja en una textura (SubViewport + _draw)
#  cuyos ejes son ANGULOS respecto al morro de la nave: x la guiñada, y el
#  cabeceo. El shader del cristal (cristal_cabina.gdshader) mira, para cada
#  pixel del vidrio, la direccion del rayo que va del ojo a ese pixel, la
#  pasa a esos angulos y lee la textura. Resultado:
#
#    - colimado: un simbolo que marca una direccion (el horizonte, el
#      destino) se queda encima de lo que marca aunque la cabeza se mueva,
#      como en un HUD de verdad;
#    - solo en el cristal: los montantes, el tablero y las pantallas lo
#      tapan, y la escarcha, el polvo y el sol lo lavan.
#
#  QUE PINTA
#    - cruz del morro y vector de trayectoria (hacia donde va la nave);
#    - horizonte y escalera de cabeceo cada diez grados (solo en atmosfera;
#      en el vacio no hay suelo: se quitan rumbo, altura y escalera y sale
#      el marcador de la trayectoria contraria, para frenar);
#    - cinta de rumbo arriba (norte = eje del planeta), velocidad a la
#      izquierda, altura y velocidad vertical a la derecha;
#    - el DESTINO: la puerta del pasillo si la torre ha autorizado; si no,
#      el puesto del contrato en curso; si no, el objetivo fijado. Fuera
#      del campo, una flecha en el borde;
#    - con pasillo, las agujas de senda (como un ILS): lateral y vertical;
#    - la linea de la torre: ciudad y si hay autorizacion o espera;
#    - el SALTO (MotorSalto.gd), con rumbo fijado: la estrella de destino
#      con su cono de alineacion (el morro tiene que entrar en el circulo),
#      la carga, lo que falta y, listo, la orden de tirar de la palanca.
#
#  Solo sentado a los mandos (la camara de cabina). Fuera no se ve: un HUD
#  solo se lee desde el ojo del piloto.
# ============================================================

const ANCHO := 1280
const ALTO := 800
# Campo angular de la textura (grados) y donde cae su centro. El tablero
# tapa el cristal por debajo de unos diez grados bajo el morro: el HUD se
# centra algo por encima para que quepa entero en el vidrio. La proporcion
# del campo es la de la textura (pixeles cuadrados).
const CAMPO_H := 72.0
const CAMPO_V := 45.0
const CENTRO_V := 7.0
const COLOR := Color(0.25, 1.0, 0.30)
const COLOR_AVISO := Color(1.0, 0.75, 0.25)

var _vp: SubViewport
var _lienzo: Control
var _nave: Node3D = null
var _pos_ant := Vector3.INF
var _vel := Vector3.ZERO
var _vs := 0.0
var _activo := false
var _datos: Dictionary = {}


func _ready() -> void:
	name = "HudCristal"
	add_to_group("hud_cristal")
	_vp = SubViewport.new()
	_vp.size = Vector2i(ANCHO, ALTO)
	_vp.transparent_bg = true
	# Fondo transparente: sin FSR ni FXAA de serie (project.godot), que lo dejan opaco.
	_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_vp.scaling_3d_scale = 1.0
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_lienzo = Control.new()
	_lienzo.size = Vector2(ANCHO, ALTO)
	_lienzo.draw.connect(_dibuja)
	_vp.add_child(_lienzo)


## Se esta viendo el HUD (sentado y con cupula). El marcador de pantalla de
## los contratos se calla mientras tanto.
func activo() -> bool:
	return _activo


func textura() -> Texture2D:
	return _vp.get_texture()


func _process(delta: float) -> void:
	_nave = _nave_local()
	var salpica = _nave.get("salpicadura") if _nave else null
	var cabina: bool = _nave != null and bool(_nave.get("_en_cabina"))
	_activo = cabina and salpica != null and salpica.tiene_cristal()
	if salpica != null and salpica.has_method("set_hud"):
		salpica.set_hud(textura() if _activo else null, _base(), CENTRO_V, CAMPO_H, CAMPO_V)
	if not _activo:
		_pos_ant = Vector3.INF
		return
	# Velocidad medida (la del mundo, no la del servidor): suave.
	var p := _nave.global_position
	if _pos_ant != Vector3.INF and delta > 0.0:
		var v := (p - _pos_ant) / delta
		# Un salto (teletransporte, cambio de sistema) no es velocidad.
		if v.length() < 3000.0:
			_vel = _vel.lerp(v, clampf(delta * 6.0, 0.0, 1.0))
	_pos_ant = p
	_lienzo.queue_redraw()


func _nave_local() -> Node3D:
	var main := get_node_or_null("/root/Main")
	var red := get_node_or_null("/root/NetworkManager")
	if main == null or red == null:
		return null
	var n = main.active_ships.get(red.local_player_id)
	return n if n != null and is_instance_valid(n) else null


## Base del HUD en el mundo: derecha, arriba y morro de la nave.
func _base() -> Basis:
	if _nave == null:
		return Basis.IDENTITY
	var piv := _nave.get_node_or_null("VisualPivot") as Node3D
	var b: Basis = piv.global_transform.basis.orthonormalized() if piv else _nave.global_transform.basis.orthonormalized()
	# El +X local es la IZQUIERDA (morro a +Z, ver ShipController).
	return Basis(-b.x, b.y, b.z)


# ---------------------------------------------------------------- proyeccion

## Direccion del mundo -> pixel de la textura. INF si queda detras.
func _proy(dir: Vector3, base: Basis) -> Vector2:
	var l := Vector3(dir.dot(base.x), dir.dot(base.y), dir.dot(base.z))
	if l.z <= 0.02:
		return Vector2.INF
	var guinada := rad_to_deg(atan2(l.x, l.z))
	var cabeceo := rad_to_deg(atan2(l.y, Vector2(l.x, l.z).length()))
	return Vector2((0.5 + guinada / CAMPO_H) * ANCHO, (0.5 - (cabeceo - CENTRO_V) / CAMPO_V) * ALTO)


func _px_por_grado() -> float:
	return ANCHO / CAMPO_H


# ---------------------------------------------------------------- dibujo

func _dibuja() -> void:
	if not _activo or _nave == null:
		return
	var base := _base()
	var f := ThemeDB.fallback_font
	var cam := get_viewport().get_camera_3d()
	var ojo: Vector3 = cam.global_position if cam else _nave.global_position
	# Fuera de la atmosfera no hay suelo al que referir nada: sin horizonte,
	# ni rumbo, ni altura. Queda lo que vale en el vacio: morro, trayectoria
	# y su contraria (para frenar), velocidad y destino.
	var atmosfera := bool(_nave.get("is_in_atmosphere"))
	var arriba := _arriba() if atmosfera else Vector3.ZERO

	# --- Morro: una W ---
	var m := _proy(base.z, base)
	if m != Vector2.INF:
		var w := PackedVector2Array([m + Vector2(-26, 0), m + Vector2(-13, 0), m + Vector2(-6, 9),
			m + Vector2(0, 0), m + Vector2(6, 9), m + Vector2(13, 0), m + Vector2(26, 0)])
		_lienzo.draw_polyline(w, COLOR, 2.6, true)

	# --- Vector de trayectoria ---
	if _vel.length() > 4.0:
		var fp := _proy(_vel.normalized(), base)
		if fp != Vector2.INF:
			_lienzo.draw_arc(fp, 9.0, 0, TAU, 28, COLOR, 2.6, true)
			_lienzo.draw_line(fp + Vector2(9, 0), fp + Vector2(24, 0), COLOR, 2.6, true)
			_lienzo.draw_line(fp + Vector2(-9, 0), fp + Vector2(-24, 0), COLOR, 2.6, true)
			_lienzo.draw_line(fp + Vector2(0, -9), fp + Vector2(0, -18), COLOR, 2.6, true)
		# En el vacio, tambien la contraria: apuntar ahi y empujar es frenar.
		if not atmosfera:
			var rp := _proy(-_vel.normalized(), base)
			if rp != Vector2.INF:
				_lienzo.draw_arc(rp, 11.0, 0, TAU, 28, COLOR, 2.4, true)
				_lienzo.draw_line(rp + Vector2(-7, -7), rp + Vector2(7, 7), COLOR, 2.4, true)
				_lienzo.draw_line(rp + Vector2(-7, 7), rp + Vector2(7, -7), COLOR, 2.4, true)
				_lienzo.draw_line(rp + Vector2(0, -11), rp + Vector2(0, -22), COLOR, 2.4, true)
				_lienzo.draw_line(rp + Vector2(-11, 0), rp + Vector2(-22, 0), COLOR, 2.4, true)
				_lienzo.draw_line(rp + Vector2(11, 0), rp + Vector2(22, 0), COLOR, 2.4, true)

	# --- Horizonte y escalera ---
	if arriba != Vector3.ZERO:
		var h := base.z - arriba * base.z.dot(arriba)
		if h.length_squared() < 0.0001:
			h = base.y - arriba * base.y.dot(arriba)
		h = h.normalized()
		var e := h.cross(arriba).normalized()
		_linea_mundo(h, e, arriba, 0.0, 38.0, 0.0, base, true, f)
		for th in [-30, -20, -10, 10, 20, 30]:
			_linea_mundo(h, e, arriba, float(th), 7.0, 2.0, base, false, f)

	# --- Cinta de rumbo ---
	_cinta_rumbo(base, arriba, f)

	# --- Velocidad y altura ---
	var vel := _vel.length()
	var alt := float(_nave.get("altitude"))
	var vs := _vel.dot(arriba) if arriba != Vector3.ZERO else 0.0
	_vs = lerpf(_vs, vs, 0.1)
	_caja(Vector2(ANCHO * 0.5 - 340, ALTO * 0.5 + 40), tr("%d") % roundi(vel), "M/S", f)
	if atmosfera:
		_caja(Vector2(ANCHO * 0.5 + 340, ALTO * 0.5 + 40), tr("%d") % roundi(alt), "ALT", f)
		_lienzo.draw_string(f, Vector2(ANCHO * 0.5 + 290, ALTO * 0.5 + 100), tr("VS %+d") % roundi(_vs),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 35, COLOR)

	# --- Torre ---
	var torre := get_tree().get_first_node_in_group("torre")
	var e_t: Dictionary = torre.estado if torre else {}
	var linea_torre := ""
	var col_torre := COLOR
	if bool(e_t.get("enZona", false)):
		linea_torre = tr("TORRE ") + str(e_t.get("ciudad", "")).to_upper()
		if bool(e_t.get("autorizado", false)):
			linea_torre += "  ·  AUTORIZADO"
		elif bool(e_t.get("espera", false)):
			# El puesto en la cola de la boca del hangar (server/hangar_ciudad.js).
			var puesto := int(e_t.get("puesto", 0))
			linea_torre += (tr("  ·  EN ESPERA, N.º %d EN LA COLA") % puesto) if puesto > 1 else "  ·  EN ESPERA"
			col_torre = COLOR_AVISO
		else:
			linea_torre += "  ·  CTRL+T PEDIR PISTA"
	if linea_torre != "":
		_texto_centrado(Vector2(ANCHO * 0.5, 120), linea_torre, 25, col_torre, f)

	# --- Destino ---
	var pasillo := get_tree().get_first_node_in_group("pasillo")
	var guia: Dictionary = pasillo.guia(ojo) if pasillo and pasillo.has_method("guia") else {}
	var dest := Vector3.INF
	var etiqueta := ""
	if not guia.is_empty():
		dest = guia["puerta"] if str(guia["tramo"]) == "rampa" else guia["puerta"] - guia["arriba"] * 560.0
		etiqueta = "PUERTA" if str(guia["tramo"]) == "rampa" else "PLATAFORMA"
	else:
		# La ruta marcada en DESTINOS o el puesto del contrato (MapaMovil.destino).
		var mapa := get_tree().get_first_node_in_group("mapa_movil")
		var d: Dictionary = mapa.destino(ojo) if mapa else {}
		if d.has("pos"):
			dest = d["pos"]
			etiqueta = str(d.get("nombre", "DESTINO")).to_upper()
	if dest != Vector3.INF:
		_marca_destino(dest - ojo, etiqueta + "  " + _distancia(ojo.distance_to(dest)), base, f)

	# --- Agujas de senda ---
	if not guia.is_empty():
		_agujas(guia, f)

	# --- Salto ---
	_salto(base, f)


func _arriba() -> Vector3:
	var a: Vector3 = _nave.get("arriba_servidor") if _nave.get("arriba_servidor") != null else Vector3.ZERO
	if _nave.has_method("_busca_planeta"):
		var pl: Node3D = _nave._busca_planeta()
		if pl != null:
			a = (_nave.global_position - pl.global_position).normalized()
	return a.normalized() if a.length_squared() > 0.5 else Vector3.ZERO


## Una linea de la escalera: `th` grados de cabeceo, de `ancho` grados a
## cada lado del rumbo, con un hueco central de `hueco` grados.
func _linea_mundo(h: Vector3, e: Vector3, arriba: Vector3, th: float, ancho: float, hueco: float,
		base: Basis, horizonte: bool, f: Font) -> void:
	var t := deg_to_rad(th)
	var pasos := 12
	for lado in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		for i in pasos + 1:
			var phi := deg_to_rad(lado * lerpf(hueco, ancho, float(i) / float(pasos)))
			var d := (h * cos(phi) + e * sin(phi)) * cos(t) + arriba * sin(t)
			var p := _proy(d, base)
			if p != Vector2.INF:
				pts.append(p)
		if pts.size() < 2:
			continue
		if th < 0.0:
			# Por debajo del horizonte, a trazos.
			for i in range(0, pts.size() - 1, 2):
				_lienzo.draw_line(pts[i], pts[i + 1], COLOR, 3.0, true)
		else:
			_lienzo.draw_polyline(pts, COLOR, 3.6 if horizonte else 3.0, true)
		if not horizonte:
			var extremo: Vector2 = pts[pts.size() - 1]
			_lienzo.draw_string(f, extremo + Vector2(8 if lado > 0 else -34, 6), tr("%d") % absi(int(th)),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 31, COLOR)


func _cinta_rumbo(base: Basis, arriba: Vector3, f: Font) -> void:
	if arriba == Vector3.ZERO or _nave == null:
		return
	var norte := Vector3.UP
	var pl: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	if pl != null:
		norte = pl.global_transform.basis.y.normalized()
	var n := norte - arriba * norte.dot(arriba)
	if n.length_squared() < 0.0001:
		return
	n = n.normalized()
	var este := n.cross(arriba).normalized()
	var h := base.z - arriba * base.z.dot(arriba)
	if h.length_squared() < 0.0001:
		return
	var rumbo := fposmod(rad_to_deg(atan2(h.dot(este), h.dot(n))), 360.0)
	var y := 52.0
	var cx := ANCHO * 0.5
	var ppg := 6.0
	for k in range(-40, 41):
		var g := floori(rumbo) + k
		if g % 5 != 0:
			continue
		var x := cx + (float(g) - rumbo) * ppg
		if absf(x - cx) > 250.0:
			continue
		var largo := 12.0 if g % 10 == 0 else 6.0
		_lienzo.draw_line(Vector2(x, y), Vector2(x, y + largo), COLOR, 3.0)
		if g % 30 == 0:
			var gg := posmod(g, 360)
			var nombre: String = {0: "N", 90: "E", 180: "S", 270: "O"}.get(gg, "%d" % (gg / 10))
			_texto_centrado(Vector2(x, y - 6), nombre, 22, COLOR, f)
	_lienzo.draw_colored_polygon(PackedVector2Array([Vector2(cx, y + 16), Vector2(cx - 7, y + 26), Vector2(cx + 7, y + 26)]), COLOR)
	_texto_centrado(Vector2(cx, y + 46), tr("%03d") % roundi(rumbo) if roundi(rumbo) < 360 else "000", 25, COLOR, f)


func _caja(c: Vector2, valor: String, rotulo: String, f: Font) -> void:
	var r := Rect2(c - Vector2(62, 21), Vector2(124, 42))
	_lienzo.draw_rect(r, COLOR, false, 3.0)
	_texto_centrado(c + Vector2(0, 11), valor, 31, COLOR, f)
	_texto_centrado(c + Vector2(0, -30), rotulo, 20, COLOR, f)


func _texto_centrado(p: Vector2, t: String, tam: int, c: Color, f: Font) -> void:
	var w := f.get_string_size(tr(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	_lienzo.draw_string(f, p - Vector2(w * 0.5, 0), tr(t), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, c)


func _marca_destino(hacia: Vector3, etiqueta: String, base: Basis, f: Font) -> void:
	var dir := hacia.normalized()
	var p := _proy(dir, base)
	var dentro := Rect2(Vector2(60, 60), Vector2(ANCHO - 120, ALTO - 120))
	if p != Vector2.INF and dentro.has_point(p):
		var s := 12.0
		_lienzo.draw_polyline(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s),
			p + Vector2(-s, 0), p + Vector2(0, -s)]), COLOR, 3.0, true)
		_lienzo.draw_string(f, p + Vector2(18, 6), tr(etiqueta), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, COLOR)
		return
	# Fuera del campo: flecha en el borde, hacia donde hay que girar.
	var l := Vector3(dir.dot(base.x), dir.dot(base.y), dir.dot(base.z))
	var d2 := Vector2(l.x, -l.y)
	if d2.length() < 0.001:
		d2 = Vector2(0, -1)
	d2 = d2.normalized()
	var c := Vector2(ANCHO * 0.5, ALTO * 0.5)
	var k := minf((ANCHO * 0.5 - 80) / maxf(absf(d2.x), 0.001), (ALTO * 0.5 - 80) / maxf(absf(d2.y), 0.001))
	var punta := c + d2 * k
	var perp := Vector2(-d2.y, d2.x)
	_lienzo.draw_colored_polygon(PackedVector2Array([punta + d2 * 16, punta - d2 * 6 + perp * 11,
		punta - d2 * 6 - perp * 11]), COLOR)
	_texto_centrado(punta - d2 * 34 + Vector2(0, 6), etiqueta, 22, COLOR, f)


## Agujas de senda: una barra vertical (lateral) y una horizontal (vertical),
## desplazadas del centro como en un ILS. Un punto = 25 m de desvio.
func _agujas(g: Dictionary, f: Font) -> void:
	var c := Vector2(ANCHO * 0.5, ALTO * 0.5 + 150)
	var r := 70.0
	_lienzo.draw_arc(c, 4, 0, TAU, 10, COLOR, 3.0)
	for k in [-2, -1, 1, 2]:
		_lienzo.draw_arc(c + Vector2(k * r / 2.0, 0), 3, 0, TAU, 8, COLOR, 1.2)
		_lienzo.draw_arc(c + Vector2(0, k * r / 2.0), 3, 0, TAU, 8, COLOR, 1.2)
	var lat := clampf(-float(g.get("lateral", 0.0)) / 50.0, -1.0, 1.0) * r
	var ver := clampf(float(g.get("vertical", 0.0)) / 50.0, -1.0, 1.0) * r
	if str(g["tramo"]) == "columna":
		# En la columna, la distancia al eje (como diana) y la altura.
		var off := clampf(float(g["lateral"]) / 40.0, 0.0, 1.0) * r
		_lienzo.draw_arc(c, maxf(off, 6.0), 0, TAU, 39, COLOR, 2.6, true)
		_texto_centrado(c + Vector2(0, r + 28), tr("COLUMNA  %d M") % roundi(float(g["distancia"])), 22, COLOR, f)
		return
	_lienzo.draw_line(c + Vector2(lat, -r), c + Vector2(lat, r), COLOR, 2.4)
	_lienzo.draw_line(c + Vector2(-r, ver), c + Vector2(r, ver), COLOR, 2.4)
	_texto_centrado(c + Vector2(0, r + 28), tr("SENDA  %.0f°") % float(g.get("angulo", 0.0)), 22, COLOR, f)


## La estrella de destino del salto y su cono: el morro tiene que entrar en
## el circulo. Debajo del centro, la carga o lo que falta; listo, la orden.
func _salto(base: Basis, f: Font) -> void:
	var motor := get_tree().get_first_node_in_group("motor_salto")
	if motor == null or not motor.con_rumbo() or motor.dir == Vector3.ZERO:
		return
	var nombre: String = str(motor.nombre_destino()).to_upper()
	var dentro: bool = motor.alineado()
	var col := COLOR if dentro else COLOR_AVISO
	var p := _proy(motor.dir, base)
	var campo := Rect2(Vector2(60, 60), Vector2(ANCHO - 120, ALTO - 120))
	if p != Vector2.INF and campo.has_point(p):
		var r: float = float(motor.alinea) * _px_por_grado()
		# El cono: continuo con el morro dentro, a trazos si no.
		if dentro:
			_lienzo.draw_arc(p, r, 0, TAU, 64, col, 2.6, true)
		else:
			for k in 32:
				if k % 2 == 0:
					_lienzo.draw_arc(p, r, TAU * k / 32.0, TAU * (k + 1) / 32.0, 4, col, 2.4, true)
		# La estrella: una cruz con hueco y un rombo pequeño.
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			_lienzo.draw_line(p + d * 9.0, p + d * 22.0, col, 2.4, true)
		var s := 5.0
		_lienzo.draw_polyline(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s),
			p + Vector2(-s, 0), p + Vector2(0, -s)]), col, 2.0, true)
		_lienzo.draw_string(f, p + Vector2(r + 10, -6), tr("SALTO  ") + nombre, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, col)
	else:
		# Fuera del campo: flecha en el borde, hacia donde girar.
		var l := Vector3(motor.dir.dot(base.x), motor.dir.dot(base.y), motor.dir.dot(base.z))
		var d2 := Vector2(l.x, -l.y)
		if d2.length() < 0.001:
			d2 = Vector2(0, -1)
		d2 = d2.normalized()
		var c := Vector2(ANCHO * 0.5, ALTO * 0.5)
		var k := minf((ANCHO * 0.5 - 70) / maxf(absf(d2.x), 0.001), (ALTO * 0.5 - 70) / maxf(absf(d2.y), 0.001))
		var punta := c + d2 * k
		var perp := Vector2(-d2.y, d2.x)
		_lienzo.draw_colored_polygon(PackedVector2Array([punta + d2 * 20, punta - d2 * 8 + perp * 14,
			punta - d2 * 8 - perp * 14]), COLOR_AVISO)
		_texto_centrado(punta - d2 * 44 + Vector2(0, 8), tr("SALTO  %d°") % roundi(float(motor.angulo)), 24, COLOR_AVISO, f)
	# Debajo del centro: carga, requisitos u orden.
	var y := ALTO * 0.5 + 230.0
	match str(motor.fase):
		"carga":
			_texto_centrado(Vector2(ANCHO * 0.5, y), tr("MOTOR DE SALTO  %.1f S") % float(motor.queda_carga()), 30, COLOR_AVISO, f)
			var ancho := 260.0
			var k: float = clampf(1.0 - float(motor.queda_carga()) / maxf(Ajustes.f("salto_carga_s", 6.0), 0.1), 0.0, 1.0)
			_lienzo.draw_rect(Rect2(ANCHO * 0.5 - ancho * 0.5, y + 12, ancho, 10), COLOR_AVISO, false, 2.0)
			_lienzo.draw_rect(Rect2(ANCHO * 0.5 - ancho * 0.5, y + 12, ancho * k, 10), COLOR_AVISO)
		"listo", "palanca":
			if motor.a_punto() or str(motor.fase) == "palanca":
				_texto_centrado(Vector2(ANCHO * 0.5, y), "PALANCA DE SALTO  [K]", 34, COLOR, f)
			else:
				var falta: Array[String] = []
				if not dentro:
					falta.append(tr("ALINEA %d°") % roundi(float(motor.angulo)))
				if not motor.rapido():
					falta.append(tr("VEL %d / %d") % [maxi(0, roundi(float(motor.vel_hacia))), roundi(float(motor.vel_min))])
				_texto_centrado(Vector2(ANCHO * 0.5, y), tr("SALTO LISTO  ·  ") + "  ·  ".join(falta), 28, COLOR_AVISO, f)


func _distancia(d: float) -> String:
	return tr("%.1f KM") % (d / 1000.0) if d >= 1000.0 else tr("%d M") % roundi(d)
