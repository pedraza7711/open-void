extends Control
## El HUD de combate, encima de todo lo demas.
##
## Lo que la recreativa hace bien y aqui faltaba:
##  - CORCHETES sobre el objetivo fijado y, si queda fuera de pantalla,
##    CHEURONES amarillos en el borde que llevan la vista hacia el.
##  - MARCA DE IMPACTO: cuatro trazos que se abren sobre la nave al pegarle.
##  - MISIL ENTRANTE: rombo rojo sobre cada misil que viene a por ti (o en
##    el borde si no lo ves), cartel que parpadea y pitido que se acelera
##    al acercarse.
##  - GOLPE RECIBIDO: el borde de la pantalla se tiñe de rojo.
##  - El CARGADOR de misiles, con la recarga del siguiente.
##  - ZOOM DE COMBATE: con la reticula en rojo la camara se acerca un poco
##    (CameraOrbit.zoom_combate).
##
## No decide nada: MainManager le pasa el objetivo y el cargador, y
## CombateFX los golpes y los misiles.

const AMARILLO := Color(1.0, 0.85, 0.2)
const ROJO := Color(1.0, 0.25, 0.2)
const CIAN := Color(0.45, 0.9, 1.0)

var fx: Node = null                  # CombateFX
var canones: Node = null             # Canones: mira y punto de adelanto
var objetivo: Node3D = null          # la nave fijada, o null
var misiles := 0
var misiles_max := 0
var recarga := 0.0                   # 0..1 del siguiente misil
var en_vuelo := true                 # a pie o posado, no se dibuja nada

var _marcas: Array = []              # [{nodo, t, misil}]
var _golpe := 0.0                    # tinte rojo del borde, 0..1
var _pitido: AudioStreamPlayer
var _hasta_pitido := 0.0
var _t := 0.0
# Lo que dibujo el ultimo _draw: reticula en rojo y sobre que nave.
var _rojo := false
var _blanco_rojo: Node3D = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pitido = AudioStreamPlayer.new()
	_pitido.stream = _tono(1320.0, 0.07)
	_pitido.volume_db = -8.0
	add_child(_pitido)


func marca_impacto(nodo: Node3D, misil: bool) -> void:
	_marcas.append({"nodo": nodo, "t": 0.0, "misil": misil})


func golpe_recibido(misil: bool) -> void:
	_golpe = maxf(_golpe, 1.0 if misil else 0.5)


func _process(delta: float) -> void:
	# Lo primero: si algo de aqui abajo fallase, el HUD no se queda
	# congelado en pantalla con lo ultimo que dibujo.
	queue_redraw()
	# Ni sobre el login ni sobre un panel abierto: la reticula y los
	# misiles se pintaban dentro del formulario y de los campos de texto.
	visible = not UIStyle.hay_modal(get_tree())
	_t += delta
	_golpe = maxf(0.0, _golpe - delta * 1.8)
	for i in range(_marcas.size() - 1, -1, -1):
		_marcas[i]["t"] += delta
		if _marcas[i]["t"] > 0.35:
			_marcas.remove_at(i)

	# El pitido del misil entrante: mas rapido cuanto mas cerca.
	var entrantes := _entrantes()
	if en_vuelo and not entrantes.is_empty():
		var cerca := 1e9
		var yo := _yo()
		for p in entrantes:
			if yo:
				cerca = minf(cerca, yo.global_position.distance_to(p))
		_hasta_pitido -= delta
		if _hasta_pitido <= 0.0:
			_pitido.play()
			_hasta_pitido = clampf(cerca / 450.0, 0.07, 0.6)
	else:
		_hasta_pitido = 0.0

	# Zoom de combate: la camara se cierra un poco mientras la reticula
	# este en rojo. Se decide en _draw (es donde se calcula el rojo) y se
	# pasa aqui, un fotograma despues, que no se nota.
	# La nave en rojo puede haber reventado desde el ultimo _draw: pasarla
	# borrada da error y cortaba este _process en cada fotograma.
	if not is_instance_valid(_blanco_rojo):
		_blanco_rojo = null
	var cam_orbita = fx.main.get("camera") if fx and fx.main else null
	if cam_orbita and cam_orbita.has_method("zoom_combate"):
		cam_orbita.zoom_combate(_rojo and en_vuelo, _blanco_rojo)


func _draw() -> void:
	_rojo = false
	var cam := get_viewport().get_camera_3d()
	# El de la ventana, no `size`: colgado de una CanvasLayer el control
	# puede no haber recibido aun su tamaño y dibujaria en un rect de 0x0.
	var tam := get_viewport_rect().size
	if _golpe > 0.0:
		_dibuja_borde_rojo(tam)
	if not en_vuelo or cam == null:
		return
	var fuente := ThemeDB.fallback_font

	# --- Mira y punto de adelanto (fase 2: se apunta con la nave) ---
	if canones and canones.en_vuelo():
		_dibuja_mira(cam, tam, fuente)

	# --- Objetivo fijado ---
	if is_instance_valid(objetivo) and objetivo.visible:
		var p := objetivo.global_position
		if _en_pantalla(cam, p, tam):
			var c := cam.unproject_position(p)
			# El tamaño de los corchetes va con lo que se ve (camara); la
			# distancia que se lee, desde la nave, como el panel de objetivo.
			var r := clampf(900.0 / maxf(cam.global_position.distance_to(p), 1.0), 16.0, 70.0)
			var yo_n := _yo()
			var d := yo_n.global_position.distance_to(p) if yo_n else cam.global_position.distance_to(p)
			_corchetes(c, r, AMARILLO)
			draw_string(fuente, c + Vector2(r + 6, -r + 12), tr("%d m" % int(d)),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, AMARILLO)
		else:
			_cheurones(cam, p, tam, AMARILLO)

	# --- Marcas de impacto ---
	for m in _marcas:
		if not is_instance_valid(m["nodo"]):
			continue
		var pm: Vector3 = m["nodo"].global_position
		if not _en_pantalla(cam, pm, tam):
			continue
		var cm := cam.unproject_position(pm)
		var k: float = m["t"] / 0.35
		var abre := lerpf(10.0, 28.0 if m["misil"] else 20.0, k)
		var col := (Color(1.0, 0.55, 0.2) if m["misil"] else Color(1, 1, 1)) * Color(1, 1, 1, 1.0 - k)
		for s: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(cm + s * abre, cm + s * (abre + 9.0), col, 3.0 if m["misil"] else 2.0, true)

	# --- Misiles que vienen a por mi ---
	var entrantes := _entrantes()
	if not entrantes.is_empty():
		var parpadeo := fmod(_t, 0.5) < 0.3
		var yo := _yo()
		var cerca := 1e9
		for p in entrantes:
			if yo:
				cerca = minf(cerca, yo.global_position.distance_to(p))
			if _en_pantalla(cam, p, tam):
				var c := cam.unproject_position(p)
				var rom := PackedVector2Array([c + Vector2(0, -11), c + Vector2(11, 0), c + Vector2(0, 11), c + Vector2(-11, 0), c + Vector2(0, -11)])
				draw_polyline(rom, ROJO, 2.0, true)
			else:
				_flecha_borde(cam, p, tam, ROJO)
		if parpadeo:
			var texto := tr("⚠ MISIL ENTRANTE") + ((tr("  %d m") % int(cerca)) if cerca < 1e8 else "")
			var ancho := fuente.get_string_size(tr(texto), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
			# Por debajo de la nave: arriba estan el panel de objetivo y los
			# avisos, y el cartel quedaba encima de ellos.
			draw_string(fuente, Vector2((tam.x - ancho) * 0.5, tam.y * 0.62), tr(texto),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ROJO)

	# --- Cargador ---
	if misiles_max > 0:
		# A la derecha de la nave, a media altura: abajo en el centro se
		# monta sobre el panel de avionica cuando esta abierto.
		var base := Vector2(tam.x * 0.5 + 250.0, tam.y * 0.5 + 60.0)
		var titulo := "MISILES [F2]"
		var tw := fuente.get_string_size(tr(titulo), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(fuente, base + Vector2(-tw * 0.5, -10), tr(titulo), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, CIAN)
		var paso := 16.0
		var x0 := base.x - (misiles_max - 1) * paso * 0.5
		for i in misiles_max:
			var c := Vector2(x0 + i * paso, base.y + 4)
			var lleno := i < misiles
			var rom := PackedVector2Array([c + Vector2(0, -6), c + Vector2(5, 0), c + Vector2(0, 6), c + Vector2(-5, 0)])
			if lleno:
				draw_colored_polygon(rom, CIAN)
			else:
				rom.append(rom[0])
				draw_polyline(rom, CIAN * Color(1, 1, 1, 0.5), 1.5, true)
		if misiles < misiles_max:
			var ancho_barra := misiles_max * paso
			var r0 := Rect2(Vector2(base.x - ancho_barra * 0.5, base.y + 14), Vector2(ancho_barra, 3))
			draw_rect(r0, CIAN * Color(1, 1, 1, 0.2))
			draw_rect(Rect2(r0.position, Vector2(ancho_barra * clampf(recarga, 0.0, 1.0), 3)), CIAN)


## La mira, fija delante del morro, y el punto de adelanto del blanco: el
## objetivo fijado o, si no hay, la nave mas alineada con el morro. El
## circulo del punto es el cono de asistencia: con la mira dentro, pega.
func _dibuja_mira(cam: Camera3D, tam: Vector2, fuente: Font) -> void:
	var nave: Node3D = fx.main.local_ship_node
	var o := nave.global_position
	var f: Vector3 = canones.morro()
	var blanco: Node3D = objetivo if is_instance_valid(objetivo) and objetivo.visible else _mejor_blanco(o, f)
	var pip = canones.punto_adelanto(blanco, o) if blanco else null
	var dist := 300.0
	if pip != null:
		dist = clampf(o.distance_to(pip), 60.0, 600.0)
	var punto_mira := o + f * dist
	var activa: bool = canones.puede_disparar()
	var col_mira := CIAN if activa else CIAN * Color(1, 1, 1, 0.35)
	var cm := Vector2.ZERO
	var mira_visible := not cam.is_position_behind(punto_mira)
	if mira_visible:
		cm = cam.unproject_position(punto_mira)
		draw_arc(cm, 16.0, 0.0, TAU, 32, col_mira, 1.5, true)
		for s: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(cm + s * 9.0, cm + s * 22.0, col_mira, 1.5, true)
		draw_circle(cm, 1.5, col_mira)
		if not bool(nave.get("armado")):
			draw_string(fuente, cm + Vector2(24, 26), tr("🔒 SEGURO [F5]"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col_mira)
		elif activa and float(nave.get("cap_energy")) < canones.CAP_COSTE * 3.0:
			draw_string(fuente, cm + Vector2(24, 26), tr("⚡ CONDENSADOR"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ROJO)
	if pip == null or cam.is_position_behind(pip):
		return
	var cp := cam.unproject_position(pip)
	# El radio del cono de asistencia a esa distancia, en pixeles.
	var lado: Vector3 = cam.global_transform.basis.x
	var borde := cam.unproject_position(pip + lado * o.distance_to(pip) * tan(canones.cono_asistencia))
	var r := clampf(cp.distance_to(borde), 7.0, 90.0)
	var dentro := mira_visible and cm.distance_to(cp) <= r
	var col := ROJO if dentro else AMARILLO
	if dentro:
		_rojo = true
		_blanco_rojo = blanco
	if not cam.is_position_behind(blanco.global_position):
		draw_line(cam.unproject_position(blanco.global_position), cp, col * Color(1, 1, 1, 0.35), 1.0, true)
	draw_arc(cp, r, 0.0, TAU, 40, col * Color(1, 1, 1, 0.6), 1.5, true)
	draw_circle(cp, 4.0, col)
	if dentro and activa:
		draw_string(fuente, cp + Vector2(r + 6, 5), tr("FUEGO"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ROJO)


## Sin objetivo fijado: la nave a tiro mas alineada con el morro.
func _mejor_blanco(o: Vector3, f: Vector3) -> Node3D:
	var mejor: Node3D = null
	var mejor_ang := deg_to_rad(25.0)
	for id in fx.main.active_ships:
		var n = fx.main.active_ships[id]
		if not canones._es_blanco(id, n):
			continue
		var hacia: Vector3 = n.global_position - o
		if hacia.length() > canones.ALCANCE * 1.5:
			continue
		var ang := f.angle_to(hacia)
		if ang < mejor_ang:
			mejor_ang = ang
			mejor = n
	return mejor


func _corchetes(c: Vector2, r: float, col: Color) -> void:
	var l := r * 0.45
	for s: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var esquina: Vector2 = c + s * r
		draw_line(esquina, esquina - Vector2(s.x * l, 0), col, 2.0, true)
		draw_line(esquina, esquina - Vector2(0, s.y * l), col, 2.0, true)


## Tres cheurones en el borde, apuntando hacia donde esta `p`.
func _cheurones(cam: Camera3D, p: Vector3, tam: Vector2, col: Color) -> void:
	var dir := _dir_pantalla(cam, p, tam)
	var centro := tam * 0.5
	var borde := _al_borde(centro, dir, tam, 60.0)
	var perp := Vector2(-dir.y, dir.x)
	for i in 3:
		var k := fmod(_t * 2.0 + i / 3.0, 1.0)
		var punta := borde - dir * (i * 14.0)
		var a := col * Color(1, 1, 1, 0.35 + 0.65 * (1.0 - absf(k - 0.5) * 2.0))
		draw_polyline(PackedVector2Array([punta - dir * 10.0 + perp * 10.0, punta, punta - dir * 10.0 - perp * 10.0]), a, 3.0, true)


func _flecha_borde(cam: Camera3D, p: Vector3, tam: Vector2, col: Color) -> void:
	var dir := _dir_pantalla(cam, p, tam)
	var punta := _al_borde(tam * 0.5, dir, tam, 34.0)
	var perp := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([punta, punta - dir * 18.0 + perp * 9.0, punta - dir * 18.0 - perp * 9.0]), col)


## Hacia donde queda `p` visto desde el centro de la pantalla. Detras de la
## camara la proyeccion sale invertida: se le da la vuelta.
func _dir_pantalla(cam: Camera3D, p: Vector3, tam: Vector2) -> Vector2:
	var local := cam.global_transform.affine_inverse() * p
	var d := Vector2(local.x, -local.y)
	if d.length() < 0.001:
		d = Vector2(0, 1)
	return d.normalized()


func _al_borde(centro: Vector2, dir: Vector2, tam: Vector2, margen: float) -> Vector2:
	var mitad := tam * 0.5 - Vector2(margen, margen)
	var kx := mitad.x / absf(dir.x) if absf(dir.x) > 0.0001 else 1e9
	var ky := mitad.y / absf(dir.y) if absf(dir.y) > 0.0001 else 1e9
	return centro + dir * minf(kx, ky)


func _en_pantalla(cam: Camera3D, p: Vector3, tam: Vector2) -> bool:
	if cam.is_position_behind(p):
		return false
	var c := cam.unproject_position(p)
	return c.x >= 0 and c.y >= 0 and c.x <= tam.x and c.y <= tam.y


func _dibuja_borde_rojo(tam: Vector2) -> void:
	# Cuatro bandas que se desvanecen hacia dentro.
	var pasos := 10
	var grosor := 90.0
	for i in pasos:
		var k := 1.0 - float(i) / pasos
		var col := Color(0.9, 0.05, 0.02, 0.07 * k * _golpe)
		var g := grosor * float(i + 1) / pasos
		draw_rect(Rect2(0, 0, tam.x, g), col)
		draw_rect(Rect2(0, tam.y - g, tam.x, g), col)
		draw_rect(Rect2(0, 0, g, tam.y), col)
		draw_rect(Rect2(tam.x - g, 0, g, tam.y), col)


func _entrantes() -> Array:
	if fx == null or not fx.has_method("misiles_contra"):
		return []
	return fx.misiles_contra(NetworkManager.local_player_id)


func _yo() -> Node3D:
	if fx == null or fx.main == null:
		return null
	var n = fx.main.get("local_ship_node")
	return n if is_instance_valid(n) else null


func _tono(freq: float, dur: float) -> AudioStreamWAV:
	var fs := 22050
	var n := int(fs * dur)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	for i in n:
		var t := float(i) / fs
		var env := clampf(t / 0.005, 0.0, 1.0) * clampf((dur - t) / 0.01, 0.0, 1.0)
		var v := (1.0 if sin(TAU * freq * t) > 0.0 else -1.0) * 0.35 * env
		datos.encode_s16(i * 2, int(v * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = fs
	w.data = datos
	return w
