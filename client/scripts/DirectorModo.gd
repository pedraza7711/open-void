extends Node

# ============================================================
#  MODO DIRECTOR: ANIMATICAS PARA LOS CORTOS DEL JUEGO
#
#  Solo para admins (los del editor de mapa: NetworkManager.es_admin). Vive
#  dentro del modo foto (Ctrl+P): la camara libre es la suya, y aqui se le
#  añade una linea de tiempo de PLANOS (AnimaticaCurva.gd tiene las cuentas).
#
#    [B]          abre o cierra el panel del director
#    [F]          marca un punto de camara en el plano elegido
#    [G]          reproduce el plano elegido (o lo para)
#    [Mayus]+[G]  reproduce la animatica entera
#    [Esc]        para la reproduccion
#    Ctrl+Mayus+R fuera del modo foto: graba una TOMA de actores (DirectorTomas.gd)
#
#  ESCENARIO Y MONTAJE (fase 3): la hora del sol, las nubes, el temporal y los
#  nombres de la animatica (DirectorEscenario.gd, solo en esta pantalla y
#  reversible), y por plano los fundidos, los rotulos y la voz en off del F5
#  (DirectorMontaje.gd, una capa sobre la imagen que sale en el video).
#
#  RENDER (fase 4): "Renderizar" lanza otro proceso del juego que la rueda a
#  fotogramas fijos con el grabador de video de Godot y monta el MP4 con las
#  voces (DirectorRender.gd lo lanza y lo monta; RodajeRender.gd es ese proceso).
#
#  TOMAS (fase 2): lo que se grabo jugando se repite con copias al reproducir y
#  al ensayar. La barra "Escena" del panel pone a los actores en cualquier
#  instante para encuadrar, y un punto nuevo toma ese instante. Un plano de
#  seguir u orbita puede tener por objetivo a un actor de una toma.
#
#  Los puntos se guardan en el marco de su ANCLA, no en coordenadas del
#  mundo: un plano libre va pegado al planeta mas cercano (si el planeta gira,
#  el plano gira con el, como una grua en el suelo), uno de seguir va en el
#  marco del objetivo (la camara viaja con la nave), y una orbita gira
#  alrededor del objetivo con la vertical del sitio. Asi una animatica
#  guardada se vuelve a rodar igual otro dia.
#
#  Todo pasa en la pantalla del admin: ni el servidor ni los demas pilotos se
#  enteran. Las animaticas se guardan en user://animaticas/<nombre>.json. El
#  render a fotogramas fijos (fase 4) las lee de ahi.
# ============================================================

const C := preload("res://scripts/AnimaticaCurva.gd")
const TOMAS := preload("res://scripts/DirectorTomas.gd")
const ESCENARIO := preload("res://scripts/DirectorEscenario.gd")
const MONTAJE := preload("res://scripts/DirectorMontaje.gd")
const RENDER := preload("res://scripts/DirectorRender.gd")
const CARAVANAS_RELOJ := preload("res://scripts/CaravanasPlaneta.gd")
const HIPER := preload("res://scripts/EfectoHiperespacio.gd")

const CARPETA := "user://animaticas"
const SEPARACION := 3.0          # segundos entre un punto nuevo y el anterior, de serie
const ANCHO := 330.0

var _main: Node = null
var _foto: Node = null
var animatica: Dictionary = C.nueva("corto")
var plano_i := -1
var punto_i := -1

# Reproduccion: "" parada, "plano" o "todo".
var _modo := ""
var _t := 0.0
# Para los bancos: tiempo que avanza cada fotograma (0 = el real).
var paso_fijo := 0.0
# El contador de tiempo arriba a la izquierda mientras se reproduce. Para ensayar; al
# rodar de verdad, la imagen sale limpia.
var mostrar_reloj := false

var _panel: PanelContainer = null
var _lista_planos: ItemList = null
var _lista_puntos: ItemList = null
var _nombre: LineEdit = null
var _archivos: OptionButton = null
var _objetivo: OptionButton = null
var _suave: CheckBox = null
var _t_punto: SpinBox = null
var _caja_orbita: VBoxContainer = null
var _fila_duracion: HBoxContainer = null
var _caja_seguir: VBoxContainer = null
var _seg := {}                   # mandos de la persecucion de un seguir sin puntos
var _seg_nivelado: CheckBox = null
var _orb := {}
var _reloj: Label = null
var _tiempo_total: Label = null

# Fase 2: tomas de actores.
var tomas: Node = null
var con_otros := true            # grabar tambien a los de alrededor
var escena_t := 0.0              # el instante en que estan puestos los actores al editar
var _t_actores := 0.0            # el instante en que estan puestos ahora (editando o reproduciendo)
var _lista_tomas: ItemList = null
var _inicio_toma: SpinBox = null
var _escena: HSlider = null
var _escena_lbl: Label = null
var toma_i := -1

# Fase 3: escenario y montaje.
var escenario: Node = null
var montaje: Control = null
var _ui := {}                    # mandos del escenario y del montaje, por nombre
var _rotulos_lista: ItemList = null
var _voz_estado: Label = null

# Fase 4: render.
var render: Node = null
var _render_estado: Label = null
var _render_fps := 60
var _render_res := "1920x1080"

# El guion (animatica["guion"]): el siguiente suceso por emitir y el instante hasta el que van emitidos.
var _guion_i := 0
var _guion_t := -1.0


func setup(main: Node, foto: Node) -> void:
	_main = main
	_foto = foto
	foto.director = self


func _ready() -> void:
	tomas = TOMAS.new()
	tomas.name = "Tomas"
	tomas.setup(_main, _foto)
	add_child(tomas)
	escenario = ESCENARIO.new()
	escenario.name = "Escenario"
	escenario.setup(_main, _foto)
	add_child(escenario)
	render = RENDER.new()
	render.name = "Render"
	add_child(render)
	render.al_cambiar = func(t: String):
		if _render_estado:
			_render_estado.text = t
		if _foto and ModoFoto.activo:
			_foto.avisa(t, 3.0)
	montaje = MONTAJE.new()
	montaje.name = "Montaje"
	var raiz_m: Control = _foto.raiz_ui() if _foto else null
	if raiz_m != null:
		raiz_m.add_child(montaje)
		# Debajo de todo lo demas del modo foto: las bandas no tapan los paneles.
		raiz_m.move_child(montaje, 0)
	else:
		add_child(montaje)
	_construye_ui()
	set_process(false)


# ------------------------------------------------------------
#  Lo que pregunta el modo foto
# ------------------------------------------------------------

func es_admin() -> bool:
	if OS.get_environment("DIRECTOR") == "1":
		return true
	var red := get_node_or_null("/root/NetworkManager")
	return red != null and bool(red.get("es_admin"))


func sin_limite() -> bool:
	return es_admin()


func pilotando() -> bool:
	return _modo != ""


func al_entrar() -> void:
	set_process(true)
	if es_admin():
		_foto.avisa("🎬 Modo director: [B] panel · [F] marcar punto · [G] reproducir plano · Mayús+G todo", 6.0)
		pon_escena(escena_t)
		aplica_escenario()


func al_salir() -> void:
	para()
	CARAVANAS_RELOJ.reloj_fijo = -1.0
	_efecto("hiper_para", 0.0)
	_panel.visible = false
	tomas.quita()
	escenario.restaura()
	montaje.limpia()
	montaje.pon_bandas(0.0)
	set_process(false)


func aplica_escenario() -> void:
	if not es_admin():
		return
	var esc: Dictionary = animatica.get("escenario", {})
	escenario.aplica(esc)
	montaje.pon_bandas(float(esc.get("bandas", 0.0)))


# Ctrl+Mayus+R, jugando (fuera del modo foto): empieza o termina una toma.
func atiende_fuera(ev: InputEvent) -> bool:
	if not es_admin() or not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return false
	if ev.keycode == KEY_R and ev.ctrl_pressed and ev.shift_pressed:
		if tomas.grabando():
			termina_toma()
		else:
			tomas.empieza(animatica, con_otros)
		return true
	return false


func termina_toma() -> Dictionary:
	var t: Dictionary = tomas.termina()
	if t.is_empty():
		return t
	toma_i = (animatica["tomas"] as Array).size() - 1
	_pinta()
	# Se guarda sola: una toma cuesta repetirla.
	guarda()
	return t


# Pone a los actores de las tomas en el instante t de la animatica (para encuadrar).
func pon_escena(t: float) -> void:
	escena_t = maxf(t, 0.0)
	_t_actores = escena_t
	_pon_reloj(escena_t)
	if not (animatica.get("tomas", []) as Array).is_empty():
		tomas.pon(animatica, escena_t)
	_guion_salta(escena_t)
	if _escena != null:
		_escena.set_value_no_signal(escena_t)
		_escena_lbl.text = "Escena en %.1f s" % escena_t


# Segundo de la animatica en que empieza el plano i.
func inicio_plano(i: int) -> float:
	var s := 0.0
	var planos: Array = animatica["planos"]
	for k in range(mini(i, planos.size())):
		s += C.duracion(planos[k])
	return s


# Teclas del director, antes que las del modo foto. true = atendida.
func atiende(ev: InputEvent) -> bool:
	if not es_admin() or not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return false
	# Escribiendo un nombre, las teclas son del campo.
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit or foco is SpinBox or (foco != null and foco.get_parent() is SpinBox):
		return false
	match ev.keycode:
		KEY_ESCAPE:
			if _modo != "":
				para()
				return true
		KEY_B:
			_panel.visible = not _panel.visible
			if _panel.visible:
				_refresca_objetivos()
			return true
		KEY_F:
			if _modo == "":
				marca_punto()
			return true
		KEY_G:
			if _modo != "":
				para()
			elif ev.shift_pressed:
				reproduce_todo()
			else:
				reproduce_plano()
			return true
	return false


# ------------------------------------------------------------
#  Anclas y objetivos
# ------------------------------------------------------------

func _objetivo_nodo(id: String) -> Node3D:
	if id == "" :
		return null
	if id == "yo":
		# Con tomas, «yo» es lo que se grabo de mi (la copia), no la nave de verdad: esa
		# esta escondida y quieta mientras se reproduce, y la camara se quedaba atras. En
		# el proceso de rodaje, ademas, no hay nave propia.
		var mia := _copia_mia()
		if mia != null:
			return mia
		var n: Node3D = _foto.mi_nave_o_piloto()
		return n if n != null else tomas.fuente("yo_nave")
	# Un actor de una toma: su copia.
	if id.begins_with("toma:"):
		var partes := id.split(":", false, 2)
		var k := int(partes[1]) if partes.size() > 1 else -1
		var tm: Array = animatica.get("tomas", [])
		if partes.size() < 3 or k < 0 or k >= tm.size():
			return null
		return tomas.copia_de(k, partes[2], tm[k])
	if _main != null and "active_ships" in _main and _main.active_ships.has(id):
		var n = _main.active_ships[id]
		return n as Node3D if is_instance_valid(n) else null
	return null


# La copia de mi nave (o de mi piloto) en la toma que esta corriendo ahora; si ninguna
# corre a esta hora, la de la ultima toma que acabo antes (o la primera de todas).
func _copia_mia() -> Node3D:
	var tm: Array = animatica.get("tomas", [])
	var elegida := -1
	var id := ""
	for k in range(tm.size()):
		var actores: Dictionary = tm[k].get("actores", {})
		var de_k := "yo_nave" if actores.has("yo_nave") else ("yo_piloto" if actores.has("yo_piloto") else "")
		if de_k == "":
			continue
		var ini := float(tm[k].get("inicio", 0.0))
		if elegida < 0 or ini <= _t_actores:
			elegida = k
			id = de_k
		if ini <= _t_actores and _t_actores <= ini + C.duracion_toma(tm[k]):
			break
	return tomas.copia_de(elegida, id, tm[elegida]) if elegida >= 0 else null


# El marco global en el que van los puntos (o el centro de la orbita) de un plano, o
# null si su ancla no esta (el planeta no esta cargado, el objetivo no existe).
# Con `para_puntos`, el de los puntos aunque el plano aun no tenga ninguno (al marcar el primero).
func marco(plano: Dictionary, para_puntos := false):
	var tipo := str(plano.get("tipo", "libre"))
	if tipo == "seguir" or tipo == "orbita":
		var n := _objetivo_nodo(str(plano.get("objetivo", "")))
		if n == null:
			return null
		if tipo == "seguir" and (para_puntos or not (plano.get("puntos", []) as Array).is_empty()
				or not bool(C.seguir_de(plano)["nivelado"])):
			return Transform3D(n.global_basis.orthonormalized(), n.global_position)
		# Orbita, y la persecucion de un seguir sin puntos: en el objetivo, con su rumbo
		# pero con la vertical del sitio (el horizonte no se tuerce aunque la nave se incline).
		var arriba: Vector3 = _foto.vertical_en(n.global_position)
		var fwd := n.global_basis.z
		fwd = (fwd - arriba * fwd.dot(arriba))
		if fwd.length() < 0.01:
			fwd = arriba.cross(Vector3.RIGHT if absf(arriba.x) < 0.9 else Vector3.FORWARD)
		fwd = fwd.normalized()
		return Transform3D(Basis(arriba.cross(fwd).normalized(), arriba, fwd), n.global_position)
	var ancla := str(plano.get("ancla", "espacio"))
	if ancla.begins_with("planeta:"):
		var pid := ancla.substr(8)
		if _main != null and "active_ships" in _main and _main.active_ships.has(pid) and is_instance_valid(_main.active_ships[pid]):
			var p := _main.active_ships[pid] as Node3D
			return Transform3D(p.global_basis.orthonormalized(), p.global_position)
		return null
	return Transform3D.IDENTITY


func _ancla_aqui() -> String:
	var cam: Camera3D = _foto.camara()
	if cam == null:
		return "espacio"
	var p: Node3D = _foto.planeta_cercano(cam.global_position)
	if p != null and "player_id" in p and cam.global_position.distance_to(p.global_position) < 400000.0:
		return "planeta:" + str(p.get("player_id"))
	return "espacio"


# ------------------------------------------------------------
#  Editar
# ------------------------------------------------------------

func plano_actual() -> Dictionary:
	var planos: Array = animatica["planos"]
	return planos[plano_i] if plano_i >= 0 and plano_i < planos.size() else {}


func nuevo_plano(tipo: String) -> void:
	var objetivo := ""
	if tipo != "libre":
		objetivo = str(_objetivo.get_item_metadata(_objetivo.selected)) if _objetivo.item_count > 0 and _objetivo.selected >= 0 else "yo"
	var p := C.plano_nuevo(tipo, _ancla_aqui() if tipo == "libre" else "", objetivo)
	(animatica["planos"] as Array).append(p)
	plano_i = (animatica["planos"] as Array).size() - 1
	punto_i = -1
	# Con tomas, la orbita y el seguir sin puntos duran lo que le queda a la toma desde
	# donde empieza el plano: [G] rueda el recorrido entero (antes, 3 u 8 s fijos).
	if tipo != "libre" and not (animatica.get("tomas", []) as Array).is_empty():
		var queda := TOMAS.fin_de_tomas(animatica) - inicio_plano(plano_i)
		if queda > 1.0:
			p["duracion"] = snappedf(queda, 0.1)
	if tipo == "orbita":
		# La orbita empieza donde esta la camara ahora, alrededor del objetivo.
		var m = marco(p)
		var cam: Camera3D = _foto.camara()
		if m != null and cam != null:
			var l: Vector3 = (m as Transform3D).affine_inverse() * cam.global_position
			p["orbita"]["radio"] = maxf(Vector2(l.x, l.z).length(), 2.0)
			p["orbita"]["alto"] = l.y
			p["orbita"]["angulo0"] = rad_to_deg(atan2(l.x, l.z))
			p["orbita"]["fov"] = cam.fov
	if tipo == "seguir":
		# Si la camara esta cerca del objetivo, la persecucion empieza desde donde esta.
		var m = marco(p)
		var cam: Camera3D = _foto.camara()
		if m != null and cam != null and cam.global_position.distance_to((m as Transform3D).origin) < 400.0:
			seguir_desde_camara(false)
	_pinta()
	_foto.avisa("Plano %d (%s) creado" % [plano_i + 1, tipo] + (
		" · elige la cámara en «Persecución» o márcala con [F]" if tipo == "seguir" else ""), 4.0 if tipo == "seguir" else 2.0)


# La persecucion del plano seguir elegido, desde donde esta ahora la camara libre: a que
# distancia, altura y lado de la nave, y su campo de vision. La mira no se toca.
func seguir_desde_camara(avisa := true) -> void:
	var p := plano_actual()
	if p.is_empty() or str(p["tipo"]) != "seguir":
		return
	var m = marco(p)
	var cam: Camera3D = _foto.camara()
	if m == null or cam == null:
		_foto.avisa("No está el objetivo de este plano", 3.0)
		return
	var o := C.seguir_de(p)
	o.merge(C.seguir_desde((m as Transform3D).affine_inverse() * cam.global_position), true)
	o["fov"] = cam.fov
	p["seguir"] = o
	if avisa:
		_pinta()
		_foto.avisa("Persecución desde la cámara: %.0f m, %.0f m de alto, %.0f°" % [o["distancia"], o["alto"], o["angulo"]], 2.5)


# Pone la camara como quedaria el plano en el instante de la escena: se ve lo que se elige.
func _vista_del_plano() -> void:
	var p := plano_actual()
	if p.is_empty() or pilotando():
		return
	if _coloca(p, clampf(escena_t - inicio_plano(plano_i), 0.0, C.duracion(p))):
		_foto.toma_mando_desde_camara()


func marca_punto() -> void:
	var p := plano_actual()
	if p.is_empty():
		nuevo_plano("libre")
		p = plano_actual()
	if str(p["tipo"]) == "orbita":
		_foto.avisa("Una órbita no lleva puntos: ajusta radio, altura y vueltas en el panel", 3.0)
		return
	var m = marco(p, true)
	var cam: Camera3D = _foto.camara()
	if m == null or cam == null:
		_foto.avisa("No está el ancla de este plano (¿el objetivo se ha ido?)", 3.0)
		return
	var pts: Array = p["puntos"]
	var t := 0.0 if pts.is_empty() else float(pts[pts.size() - 1]["t"]) + SEPARACION
	# Con tomas, el punto es del instante en que estan puestos los actores (si va despues
	# del ultimo punto): se encuadra lo que se ve.
	if not (animatica.get("tomas", []) as Array).is_empty():
		var en_escena := escena_t - inicio_plano(plano_i)
		if pts.is_empty() or en_escena > float(pts[pts.size() - 1]["t"]) + 0.05:
			t = maxf(en_escena, 0.0)
	var local: Transform3D = (m as Transform3D).affine_inverse() * cam.global_transform
	pts.append(C.punto_de(local, t, cam.fov, _foto.dof_actual()))
	punto_i = pts.size() - 1
	_pinta()
	_foto.avisa("Punto %d del plano %d a los %.1f s" % [pts.size(), plano_i + 1, t], 1.8)


func borra_punto() -> void:
	var p := plano_actual()
	if p.is_empty() or punto_i < 0 or punto_i >= (p["puntos"] as Array).size():
		return
	(p["puntos"] as Array).remove_at(punto_i)
	punto_i = mini(punto_i, (p["puntos"] as Array).size() - 1)
	_pinta()


# Vuelve a marcar el punto elegido con la camara de ahora (mismo tiempo).
func reemplaza_punto() -> void:
	var p := plano_actual()
	if p.is_empty() or punto_i < 0 or punto_i >= (p["puntos"] as Array).size():
		return
	var m = marco(p, true)
	var cam: Camera3D = _foto.camara()
	if m == null or cam == null:
		return
	var t := float(p["puntos"][punto_i]["t"])
	p["puntos"][punto_i] = C.punto_de((m as Transform3D).affine_inverse() * cam.global_transform, t, cam.fov, _foto.dof_actual())
	_pinta()


func ir_al_punto() -> void:
	var p := plano_actual()
	if p.is_empty() or punto_i < 0 or punto_i >= (p["puntos"] as Array).size():
		return
	pon_escena(inicio_plano(plano_i) + float(p["puntos"][punto_i]["t"]))
	_coloca(p, float(p["puntos"][punto_i]["t"]))
	_foto.toma_mando_desde_camara()


func cambia_tiempo_punto(t: float) -> void:
	var p := plano_actual()
	if p.is_empty() or punto_i < 0 or punto_i >= (p["puntos"] as Array).size():
		return
	var pts: Array = p["puntos"]
	var pt: Dictionary = pts[punto_i]
	pt["t"] = maxf(t, 0.0)
	pts.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	punto_i = pts.find(pt)
	_pinta()


func borra_plano() -> void:
	var planos: Array = animatica["planos"]
	if plano_i < 0 or plano_i >= planos.size():
		return
	planos.remove_at(plano_i)
	plano_i = mini(plano_i, planos.size() - 1)
	punto_i = -1
	_pinta()


func mueve_plano(d: int) -> void:
	var planos: Array = animatica["planos"]
	var j := plano_i + d
	if plano_i < 0 or j < 0 or j >= planos.size():
		return
	var tmp = planos[plano_i]
	planos[plano_i] = planos[j]
	planos[j] = tmp
	plano_i = j
	_pinta()


# ------------------------------------------------------------
#  Reproducir
# ------------------------------------------------------------

func reproduce_plano() -> void:
	if plano_actual().is_empty():
		_foto.avisa("No hay plano elegido", 2.0)
		return
	_empieza("plano")


func reproduce_todo() -> void:
	if (animatica["planos"] as Array).is_empty():
		_foto.avisa("La animática no tiene planos", 2.0)
		return
	_empieza("todo")


func _empieza(modo: String) -> void:
	_modo = modo
	_t = 0.0
	_panel.visible = false
	_foto.interfaz_visible(false)
	_foto.avisa("", 0.0)
	_reloj.visible = mostrar_reloj
	aplica_escenario()
	_paso(0.0)


func para() -> void:
	if _modo == "":
		return
	_modo = ""
	_quita_misiles()
	_reloj.visible = false
	# Rodando a paso fijo (el render) no vuelve la interfaz: salia en los ultimos fotogramas.
	if paso_fijo <= 0.0:
		_foto.interfaz_visible(true)
	_foto.toma_mando_desde_camara()
	montaje.limpia()
	pon_escena(escena_t)


# Pone la camara en el instante t de un plano. false si su ancla no esta.
func _coloca(plano: Dictionary, t: float) -> bool:
	var m = marco(plano)
	if m == null:
		return false
	var e := C.evalua_plano(plano, t)
	if e.is_empty():
		return false
	_foto.pon_camara((m as Transform3D) * (e["xf"] as Transform3D), float(e["fov"]), e)
	return true


func _process(delta: float) -> void:
	if _modo != "":
		_paso(paso_fijo if paso_fijo > 0.0 else delta)


func _paso(delta: float) -> void:
	_t += delta
	var plano: Dictionary
	var t_local := _t
	var fin := 0.0
	var t_global := _t
	var i_plano := plano_i
	if _modo == "plano":
		plano = plano_actual()
		fin = C.duracion(plano)
		t_global = inicio_plano(plano_i) + _t
	else:
		var en := C.plano_en(animatica, _t)
		if int(en["i"]) < 0:
			para()
			return
		i_plano = int(en["i"])
		plano = animatica["planos"][i_plano]
		t_local = float(en["t"])
		fin = C.duracion_total(animatica)
	# Primero los actores: un plano que sigue a uno necesita su copia ya en su sitio.
	_t_actores = t_global
	if not (animatica.get("tomas", []) as Array).is_empty():
		tomas.pon(animatica, t_global)
	_pon_reloj(t_global)
	if delta <= 0.0 or t_global < _guion_t:
		_guion_salta(t_global)
	else:
		_guion_hasta(t_global)
	if plano.is_empty() or not _coloca(plano, t_local):
		if not plano.is_empty() and str(plano.get("tipo")) == "libre" and (plano.get("puntos", []) as Array).is_empty():
			_foto.avisa("Este plano no tiene puntos: coloca la cámara y márcalos con [F]", 4.0)
		else:
			_foto.avisa("Falta el ancla del plano (¿no está el objetivo?): se para", 3.0)
		para()
		return
	montaje.pinta(plano, minf(t_local, C.duracion(plano)))
	montaje.voz(plano, t_local, str(i_plano))
	_reloj.text = "▶ %05.2f / %05.2f s" % [minf(_t, fin), fin]
	if _t >= fin:
		para()


# ------------------------------------------------------------
#  El guion: mensajes del servidor fingidos, a su segundo
# ------------------------------------------------------------

# El reloj de manadas y caravanas en el instante t, si el escenario lo fija ("reloj": s del servidor).
func _pon_reloj(t: float) -> void:
	var r := float(animatica.get("escenario", {}).get("reloj", -1.0))
	CARAVANAS_RELOJ.reloj_fijo = r + t if r > 0.0 and ModoFoto.activo else -1.0


# ------------------------------------------------------------
#  Combate (guion: efectos misil, laser y explosion), con las piezas de CombateFX
# ------------------------------------------------------------
#
#   misil      d: {ancla, ruta: [[t, x, y, z], ...] (t desde que sale), escala, nave}: el misil del
#              juego (cuerpo, tobera y humo) por esa ruta; al final revienta (nave: la de una nave).
#   laser      d: {ancla, o: [x, y, z], dir: [x, y, z], v, vida, propio}: un proyectil de laser.
#   explosion  d: {ancla, p: [x, y, z], escala, nave}.

const ESTELA_HUMO := preload("res://scripts/EstelaHumo.gd")
const COMBATE_FX := preload("res://scripts/CombateFX.gd")
var _misiles_fx: Array = []
var _n_fx := 0
var _t_misiles := -1.0


func _fx() -> Node:
	return _main.get("combate_fx") if _main else null


func _en_ancla(ancla: String, v) -> Vector3:
	var m = marco({"tipo": "libre", "ancla": ancla})
	var l: Vector3 = v if v is Vector3 else C.v3(v)
	return (m as Transform3D) * l if m != null else l


func _dir_ancla(ancla: String, v) -> Vector3:
	var m = marco({"tipo": "libre", "ancla": ancla})
	var l: Vector3 = v if v is Vector3 else C.v3(v)
	return ((m as Transform3D).basis * l).normalized() if m != null else l.normalized()


func _combate(que: String, d: Dictionary, t0: float) -> void:
	var fx := _fx()
	if fx == null:
		return
	var ancla := str(d.get("ancla", "espacio"))
	_n_fx += 1
	match que:
		"laser":
			var col: Color = COMBATE_FX.COL_PROPIO if bool(d.get("propio", true)) else COMBATE_FX.COL_AJENO
			fx._nueva_bala("dir_%d" % _n_fx, _en_ancla(ancla, d.get("o", [0, 0, 0])), _dir_ancla(ancla, d.get("dir", [0, 0, 1])),
				float(d.get("v", COMBATE_FX.VEL_LASER)), float(d.get("vida", 1.2)), col)
		"explosion":
			fx.explosion(_en_ancla(ancla, d.get("p", [0, 0, 0])), float(d.get("escala", 1.0)), bool(d.get("nave", false)))
		"misil":
			var ruta: Array = d.get("ruta", [])
			if ruta.size() < 2:
				return
			var cuerpo: Node3D = fx._cuerpo_misil()
			fx.add_child(cuerpo)
			var estela := ESTELA_HUMO.new()
			fx.add_child(estela)
			var p0 := _en_ancla(ancla, [ruta[0][1], ruta[0][2], ruta[0][3]])
			cuerpo.global_position = p0
			fx._fogonazo(p0, COMBATE_FX.COL_FUEGO)
			_misiles_fx.append({"t0": t0, "ruta": ruta, "ancla": ancla, "nodo": cuerpo, "estela": estela,
				"escala": float(d.get("escala", 1.0)), "nave": bool(d.get("nave", false)), "antes": p0})


func _avanza_misiles(t: float) -> void:
	var dt := 0.0 if _t_misiles < 0.0 else maxf(t - _t_misiles, 0.0)
	_t_misiles = t
	var fx := _fx()
	for e in _misiles_fx.duplicate():
		var ruta: Array = e["ruta"]
		var tl: float = t - float(e["t0"])
		var fin := float(ruta[ruta.size() - 1][0])
		var k := 0
		while k < ruta.size() - 2 and float(ruta[k + 1][0]) <= tl:
			k += 1
		var a: Array = ruta[k]
		var b: Array = ruta[k + 1]
		var f := clampf((tl - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-4), 0.0, 1.0)
		var l := Vector3(float(a[1]), float(a[2]), float(a[3])).lerp(Vector3(float(b[1]), float(b[2]), float(b[3])), f)
		var p := _en_ancla(str(e["ancla"]), l)
		var nodo: Node3D = e["nodo"]
		var mov: Vector3 = p - (e["antes"] as Vector3)
		if is_instance_valid(nodo):
			if mov.length() > 0.01 and fx:
				nodo.global_transform = Transform3D(fx._base_con_y(mov.normalized()), p)
			else:
				nodo.global_position = p
			var llama = nodo.get_node_or_null("Tobera/Llama")
			if llama:
				llama.scale = Vector3(1.0, randf_range(0.8, 1.35), 1.0)
			var brillo = nodo.get_node_or_null("Brillo")
			if brillo and fx:
				brillo.scale = Vector3.ONE * fx._escala_lejos(p, 50.0) * randf_range(0.85, 1.15)
		var estela = e["estela"]
		if is_instance_valid(estela) and is_instance_valid(nodo):
			estela.agrega(p - nodo.global_transform.basis.y * 0.9, maxf(dt, 1.0 / 60.0))
		e["antes"] = p
		if tl >= fin:
			if fx:
				fx.explosion(p, float(e["escala"]), bool(e["nave"]))
			if is_instance_valid(nodo):
				nodo.queue_free()
			if is_instance_valid(estela) and estela.has_method("suelta"):
				estela.suelta()
			_misiles_fx.erase(e)


func _quita_misiles() -> void:
	for e in _misiles_fx:
		if is_instance_valid(e["nodo"]):
			(e["nodo"] as Node).queue_free()
		if is_instance_valid(e["estela"]):
			(e["estela"] as Node).queue_free()
	_misiles_fx.clear()
	_t_misiles = -1.0


# El hiperespacio del juego (EfectoHiperespacio.gd), con la camara del director mirando al frente.
var _hiper: Node3D = null


func _efecto(que: String, dur: float) -> void:
	if que.begins_with("arma_"):
		escenario.arma_efecto(que, dur)
		return
	if _hiper == null or not is_instance_valid(_hiper):
		if que == "hiper_para":
			return
		_hiper = HIPER.new()
		add_child(_hiper)
	match que:
		"hiper_entrada":
			_hiper.entrada(dur)
		"hiper_tunel":
			_hiper.tunel()
		"hiper_salida":
			_hiper.salida(dur)
		_:
			_hiper.para()


func _hiper_sigue() -> void:
	if _hiper == null or not is_instance_valid(_hiper) or str(_hiper.fase) == "":
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		_hiper.adelante = -cam.global_transform.basis.z


# Emite los sucesos del guion hasta el instante t (los que quedaban entre el ultimo y t).
func _guion_hasta(t: float) -> void:
	var gu: Array = animatica.get("guion", [])
	var red := get_node_or_null("/root/NetworkManager")
	while _guion_i < gu.size() and float(gu[_guion_i]["t"]) <= t:
		var g: Dictionary = gu[_guion_i]
		if g.has("efecto") and str(g["efecto"]) in ["misil", "laser", "explosion"]:
			_combate(str(g["efecto"]), g.get("d", {}), float(g["t"]))
		elif g.has("efecto"):
			_efecto(str(g["efecto"]), float(g.get("dur", 1.5)))
		elif red and red.has_signal(str(g["senal"])):
			red.emit_signal(str(g["senal"]), (g["d"] as Dictionary).duplicate(true))
		_guion_i += 1
	_guion_t = t
	_hiper_sigue()
	_avanza_misiles(t)


# Salto a t (encuadrar, o volver a empezar): solo el ultimo estado de cada señal "*_estado"
# hasta t, con el segundo de la animacion corrido; lo que pasa y se va (una piedra) no.
func _guion_salta(t: float) -> void:
	var gu: Array = animatica.get("guion", [])
	if gu.is_empty():
		return
	var ultimo := {}
	var efecto := ""
	_guion_i = 0
	while _guion_i < gu.size() and float(gu[_guion_i]["t"]) <= t:
		var g: Dictionary = gu[_guion_i]
		if g.has("efecto"):
			efecto = str(g["efecto"])
		elif str(g["senal"]).ends_with("_estado") or str(g["senal"]).ends_with("_zona") or str(g["senal"]).ends_with("_alarma"):
			ultimo[str(g["senal"])] = g
		_guion_i += 1
	# Los misiles en vuelo no se recuperan a medias: fuera.
	_quita_misiles()
	# El hiperespacio, como quedaria en t: dentro del tunel o apagado.
	_efecto("hiper_tunel" if efecto in ["hiper_entrada", "hiper_tunel"] else "hiper_para", 0.0)
	_hiper_sigue()
	var red := get_node_or_null("/root/NetworkManager")
	# primero la zona (sin ella, el estado de una base no se acepta)
	var orden: Array = ultimo.keys()
	orden.sort_custom(func(a, b): return str(a).ends_with("_zona") and not str(b).ends_with("_zona"))
	for s in orden:
		if red and red.has_signal(s):
			red.emit_signal(s, (ultimo[s]["d"] as Dictionary).duplicate(true))
	_guion_t = t


# Guarda y lanza el render. Tarda mas que la animatica (cada fotograma se dibuja entero):
# la partida sigue abierta mientras tanto.
func renderiza() -> void:
	if (animatica["planos"] as Array).is_empty():
		_foto.avisa("La animática no tiene planos", 3.0)
		return
	var n := guarda()
	if n == "":
		return
	var motivo: String = render.lanza(n, _render_fps, _render_res)
	if motivo != "":
		_foto.avisa(motivo, 4.0)
		if _render_estado:
			_render_estado.text = "❌ " + motivo
	else:
		_foto.avisa("🎞 Render lanzado en otra ventana (%s a %d fps). Puedes seguir jugando." % [_render_res, _render_fps], 5.0)


# ------------------------------------------------------------
#  Guardar y cargar
# ------------------------------------------------------------

static func nombre_limpio(n: String) -> String:
	var out := ""
	for ch in n.strip_edges().to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		elif ch == " ":
			out += "_"
	return out.substr(0, 48) if out != "" else "corto"


func guarda() -> String:
	var n := nombre_limpio(_nombre.text)
	animatica["nombre"] = n
	DirAccess.make_dir_recursive_absolute(CARPETA)
	var f := FileAccess.open(CARPETA + "/" + n + ".json", FileAccess.WRITE)
	if f == null:
		_foto.avisa("No se pudo guardar", 3.0)
		return ""
	f.store_string(JSON.stringify(animatica, " "))
	f.close()
	_foto.avisa("Guardada: " + ProjectSettings.globalize_path(CARPETA + "/" + n + ".json"), 4.0)
	_rellena_archivos()
	return n


func carga(n: String) -> bool:
	var f := FileAccess.open(CARPETA + "/" + nombre_limpio(n) + ".json", FileAccess.READ)
	if f == null:
		return false
	tomas.quita()
	escenario.restaura()
	animatica = C.sanea(JSON.parse_string(f.get_as_text()))
	plano_i = 0 if not (animatica["planos"] as Array).is_empty() else -1
	punto_i = -1
	toma_i = -1
	_nombre.text = str(animatica["nombre"])
	_pinta()
	if ModoFoto.activo:
		aplica_escenario()
	return true


func _rellena_archivos() -> void:
	_archivos.clear()
	var d := DirAccess.open(CARPETA)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".json"):
			_archivos.add_item(f.get_basename())


# ------------------------------------------------------------
#  Panel
# ------------------------------------------------------------

func _construye_ui() -> void:
	var raiz: Control = _foto.raiz_ui() if _foto else null
	_reloj = Label.new()
	_reloj.visible = false
	_reloj.position = Vector2(16, 12)
	_reloj.add_theme_font_size_override("font_size", 14)
	_reloj.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_reloj.add_theme_constant_override("outline_size", 5)
	_reloj.modulate.a = 0.75

	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_panel.offset_left = 14
	_panel.offset_right = 14 + ANCHO
	_panel.offset_top = 120
	_panel.offset_bottom = -14
	var marco_ui := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		marco_ui.add_theme_constant_override("margin_" + lado, 10)
	_panel.add_child(marco_ui)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	marco_ui.add_child(scroll)
	var caja := VBoxContainer.new()
	caja.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caja.add_theme_constant_override("separation", 5)
	scroll.add_child(caja)

	var titulo := Label.new()
	titulo.text = "🎬  DIRECTOR"
	titulo.add_theme_font_size_override("font_size", 17)
	caja.add_child(titulo)
	var pista := Label.new()
	pista.text = "[F] punto · [G] plano · Mayús+G todo · [B] panel · [Tab] ratón"
	pista.add_theme_font_size_override("font_size", 11)
	pista.modulate = Color(0.75, 0.8, 0.9)
	caja.add_child(pista)

	var fila_n := HBoxContainer.new()
	caja.add_child(fila_n)
	_nombre = LineEdit.new()
	_nombre.text = "corto"
	_nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_n.add_child(_nombre)
	_boton(fila_n, "Guardar", guarda)
	var fila_c := HBoxContainer.new()
	caja.add_child(fila_c)
	_archivos = OptionButton.new()
	_archivos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_c.add_child(_archivos)
	_boton(fila_c, "Cargar", func():
		if _archivos.item_count > 0:
			carga(_archivos.get_item_text(_archivos.selected)))
	_tiempo_total = Label.new()
	_tiempo_total.add_theme_font_size_override("font_size", 12)
	caja.add_child(_tiempo_total)

	_construye_escenario(caja)

	caja.add_child(_titulo("Tomas de actores"))
	var pista_t := Label.new()
	pista_t.text = "Jugando, Ctrl+Mayús+R graba una toma (y la para)"
	pista_t.add_theme_font_size_override("font_size", 11)
	pista_t.modulate = Color(0.75, 0.8, 0.9)
	caja.add_child(pista_t)
	var otros := CheckBox.new()
	otros.text = "Grabar también a los de alrededor"
	otros.button_pressed = con_otros
	otros.focus_mode = Control.FOCUS_NONE
	otros.toggled.connect(func(s): con_otros = s)
	caja.add_child(otros)
	_lista_tomas = ItemList.new()
	_lista_tomas.custom_minimum_size = Vector2(0, 70)
	_lista_tomas.item_selected.connect(func(i):
		toma_i = i
		_pinta_tomas())
	caja.add_child(_lista_tomas)
	var fila_tm := HBoxContainer.new()
	caja.add_child(fila_tm)
	var lti := Label.new()
	lti.text = "Empieza en (s)"
	lti.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_tm.add_child(lti)
	_inicio_toma = SpinBox.new()
	_inicio_toma.min_value = 0.0
	_inicio_toma.max_value = 3600.0
	_inicio_toma.step = 0.1
	_inicio_toma.value_changed.connect(func(v):
		var tm: Array = animatica.get("tomas", [])
		if toma_i >= 0 and toma_i < tm.size():
			tm[toma_i]["inicio"] = v
			pon_escena(escena_t)
			_pinta_tomas())
	fila_tm.add_child(_inicio_toma)
	_boton(fila_tm, "Borrar", func():
		var tm: Array = animatica.get("tomas", [])
		if toma_i >= 0 and toma_i < tm.size():
			tm.remove_at(toma_i)
			toma_i = -1
			tomas.quita()
			pon_escena(escena_t)
			_pinta())
	_escena_lbl = Label.new()
	_escena_lbl.text = "Escena en 0.0 s"
	caja.add_child(_escena_lbl)
	_escena = HSlider.new()
	_escena.min_value = 0.0
	_escena.max_value = 60.0
	_escena.step = 1.0 / 30.0
	_escena.focus_mode = Control.FOCUS_NONE
	_escena.value_changed.connect(func(v): pon_escena(v))
	caja.add_child(_escena)

	caja.add_child(_titulo("Planos"))
	_lista_planos = ItemList.new()
	_lista_planos.custom_minimum_size = Vector2(0, 110)
	_lista_planos.item_selected.connect(func(i):
		plano_i = i
		punto_i = -1
		_pinta())
	caja.add_child(_lista_planos)
	var fila_p := HBoxContainer.new()
	caja.add_child(fila_p)
	_boton(fila_p, "+ Libre", func(): nuevo_plano("libre"))
	_boton(fila_p, "+ Seguir", func(): nuevo_plano("seguir"))
	_boton(fila_p, "+ Órbita", func(): nuevo_plano("orbita"))
	var fila_p2 := HBoxContainer.new()
	caja.add_child(fila_p2)
	_boton(fila_p2, "▲", func(): mueve_plano(-1))
	_boton(fila_p2, "▼", func(): mueve_plano(1))
	_boton(fila_p2, "Borrar plano", borra_plano)
	var fila_o := HBoxContainer.new()
	caja.add_child(fila_o)
	var et_o := Label.new()
	et_o.text = "Objetivo:"
	fila_o.add_child(et_o)
	_objetivo = OptionButton.new()
	_objetivo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_objetivo.item_selected.connect(func(i):
		var p := plano_actual()
		if not p.is_empty() and str(p["tipo"]) != "libre":
			p["objetivo"] = str(_objetivo.get_item_metadata(i))
			_pinta())
	fila_o.add_child(_objetivo)
	_boton(fila_o, "↻", _refresca_objetivos)
	_suave = CheckBox.new()
	_suave.text = "Arranque y final suaves"
	_suave.toggled.connect(func(s):
		var p := plano_actual()
		if not p.is_empty():
			p["suave"] = s)
	caja.add_child(_suave)

	_caja_orbita = VBoxContainer.new()
	caja.add_child(_caja_orbita)
	for d in [["radio", "Radio (m)", 1.0, 2000.0, 0.5], ["alto", "Altura (m)", -500.0, 2000.0, 0.5],
			["mira_alto", "Mira a altura (m)", -50.0, 200.0, 0.1], ["vueltas", "Vueltas por minuto", -60.0, 60.0, 0.1],
			["angulo0", "Ángulo inicial (°)", -360.0, 360.0, 1.0], ["fov", "Campo de visión (°)", 5.0, 140.0, 1.0]]:
		var fila := HBoxContainer.new()
		var l := Label.new()
		l.text = str(d[1])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(l)
		var sb := SpinBox.new()
		sb.min_value = float(d[2])
		sb.max_value = float(d[3])
		sb.step = float(d[4])
		var clave := str(d[0])
		sb.value_changed.connect(func(v):
			var p := plano_actual()
			if not p.is_empty() and p.get("orbita") is Dictionary:
				p["orbita"][clave] = v)
		fila.add_child(sb)
		_orb[clave] = sb
		_caja_orbita.add_child(fila)
	_caja_seguir = VBoxContainer.new()
	caja.add_child(_caja_seguir)
	var ayuda := Label.new()
	ayuda.text = "Persecución · ángulo: 0 detrás, 90 a su derecha, 180 delante, -90 a su izquierda"
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.add_theme_font_size_override("font_size", 12)
	ayuda.modulate = Color(1, 1, 1, 0.7)
	_caja_seguir.add_child(ayuda)
	for d in [["distancia", "Distancia (m)", 0.5], ["alto", "Altura (m)", 0.5], ["angulo", "Ángulo alrededor (°)", 1.0],
			["mira_alto", "Mira a altura (m)", 0.1], ["mira_delante", "Mira por delante (m)", 0.5], ["fov", "Campo de visión (°)", 1.0]]:
		var fila := HBoxContainer.new()
		var l := Label.new()
		l.text = str(d[1])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(l)
		var sb := SpinBox.new()
		var clave := str(d[0])
		sb.min_value = float(C.SEGUIR_LIMITES[clave][0])
		sb.max_value = float(C.SEGUIR_LIMITES[clave][1])
		sb.step = float(d[2])
		sb.value_changed.connect(func(v):
			var p := plano_actual()
			if not p.is_empty() and str(p["tipo"]) == "seguir":
				p["seguir"] = C.seguir_de(p)
				p["seguir"][clave] = v
				_vista_del_plano())
		fila.add_child(sb)
		_seg[clave] = sb
		_caja_seguir.add_child(fila)
	_seg_nivelado = CheckBox.new()
	_seg_nivelado.text = "Horizonte recto (si no, se inclina con la nave)"
	_seg_nivelado.toggled.connect(func(si):
		var p := plano_actual()
		if not p.is_empty() and str(p["tipo"]) == "seguir":
			p["seguir"] = C.seguir_de(p)
			p["seguir"]["nivelado"] = si
			_vista_del_plano())
	_caja_seguir.add_child(_seg_nivelado)
	var fila_s := HBoxContainer.new()
	_caja_seguir.add_child(fila_s)
	_boton(fila_s, "📷 Desde la cámara", func():
		seguir_desde_camara()
		_vista_del_plano())
	_boton(fila_s, "👁 Ver", _vista_del_plano)
	var fila_d := HBoxContainer.new()
	var ld := Label.new()
	ld.text = "Duración (s)"
	ld.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_d.add_child(ld)
	var sd := SpinBox.new()
	sd.min_value = 0.1
	sd.max_value = 600.0
	sd.step = 0.1
	sd.value_changed.connect(func(v):
		var p := plano_actual()
		if not p.is_empty():
			p["duracion"] = v
			_pinta_total())
	fila_d.add_child(sd)
	_orb["duracion"] = sd
	# Fuera de la caja de la orbita: la usa tambien el seguir sin puntos.
	_fila_duracion = fila_d
	caja.add_child(fila_d)

	caja.add_child(_titulo("Puntos del plano"))
	_lista_puntos = ItemList.new()
	_lista_puntos.custom_minimum_size = Vector2(0, 120)
	_lista_puntos.item_selected.connect(func(i):
		punto_i = i
		_pinta_punto())
	caja.add_child(_lista_puntos)
	var fila_t := HBoxContainer.new()
	caja.add_child(fila_t)
	var lt := Label.new()
	lt.text = "Tiempo (s)"
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_t.add_child(lt)
	_t_punto = SpinBox.new()
	_t_punto.min_value = 0.0
	_t_punto.max_value = 600.0
	_t_punto.step = 0.1
	_t_punto.value_changed.connect(func(v):
		var p := plano_actual()
		if not p.is_empty() and punto_i >= 0 and punto_i < (p["puntos"] as Array).size() \
				and not is_equal_approx(float(p["puntos"][punto_i]["t"]), v):
			cambia_tiempo_punto(v))
	fila_t.add_child(_t_punto)
	var fila_pt := HBoxContainer.new()
	caja.add_child(fila_pt)
	_boton(fila_pt, "+ Punto [F]", marca_punto)
	_boton(fila_pt, "Ir", ir_al_punto)
	_boton(fila_pt, "Rehacer", reemplaza_punto)
	_boton(fila_pt, "Borrar", borra_punto)

	_construye_montaje(caja)

	caja.add_child(HSeparator.new())
	var fila_r := HBoxContainer.new()
	caja.add_child(fila_r)
	_boton(fila_r, "▶ Plano [G]", reproduce_plano)
	_boton(fila_r, "▶ Todo", reproduce_todo)
	var con_reloj := CheckBox.new()
	con_reloj.text = "Ver el tiempo al reproducir"
	con_reloj.focus_mode = Control.FOCUS_NONE
	con_reloj.toggled.connect(func(s): mostrar_reloj = s)
	caja.add_child(con_reloj)
	caja.add_child(_titulo("Render a calidad perfecta"))
	_opciones(caja, "Imágenes por segundo", [["60", 60], ["30", 30]], func(v): _render_fps = int(v))
	var res_ob := _opciones(caja, "Resolución", RENDER.RESOLUCIONES, func(v): _render_res = str(v))
	res_ob.select(1)
	var png := CheckBox.new()
	png.text = "Conservar los fotogramas PNG"
	png.focus_mode = Control.FOCUS_NONE
	png.toggled.connect(func(s): render.conservar_png = s)
	caja.add_child(png)
	_boton(caja, "🎞 Renderizar", renderiza)
	_render_estado = Label.new()
	_render_estado.add_theme_font_size_override("font_size", 11)
	_render_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caja.add_child(_render_estado)
	_boton(caja, "Abrir la carpeta del vídeo", func():
		var c: String = render.carpeta_de(nombre_limpio(_nombre.text))
		DirAccess.make_dir_recursive_absolute(c)
		OS.shell_open(ProjectSettings.globalize_path(c)))
	_boton(caja, "Abrir la carpeta de animáticas", func():
		DirAccess.make_dir_recursive_absolute(CARPETA)
		OS.shell_open(ProjectSettings.globalize_path(CARPETA)))

	if raiz != null:
		raiz.add_child(_panel)
		raiz.add_child(_reloj)
	else:
		add_child(_panel)
		add_child(_reloj)
	_rellena_archivos()
	_pinta()


# ------------------------------------------------------------
#  Panel: escenario y montaje
# ------------------------------------------------------------

func _esc() -> Dictionary:
	if not animatica.has("escenario"):
		animatica["escenario"] = C.escenario_nuevo()
	return animatica["escenario"]


func _cambia_escenario() -> void:
	aplica_escenario()


func _fila_num(padre: Control, texto: String, mn: float, mx: float, paso: float, al_cambiar: Callable) -> SpinBox:
	var fila := HBoxContainer.new()
	var l := Label.new()
	l.text = texto
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(l)
	var sb := SpinBox.new()
	sb.min_value = mn
	sb.max_value = mx
	sb.step = paso
	sb.value_changed.connect(al_cambiar)
	fila.add_child(sb)
	padre.add_child(fila)
	return sb


func _opciones(padre: Control, texto: String, items: Array, al_elegir: Callable) -> OptionButton:
	var fila := HBoxContainer.new()
	var l := Label.new()
	l.text = texto
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(l)
	var ob := OptionButton.new()
	for it in items:
		ob.add_item(str(it[0]))
		ob.set_item_metadata(ob.item_count - 1, it[1])
	ob.focus_mode = Control.FOCUS_NONE
	ob.item_selected.connect(func(i): al_elegir.call(ob.get_item_metadata(i)))
	fila.add_child(ob)
	padre.add_child(fila)
	return ob


func _construye_escenario(caja: VBoxContainer) -> void:
	caja.add_child(_titulo("Escenario"))
	var sol := CheckBox.new()
	sol.text = "Fijar el sol"
	sol.focus_mode = Control.FOCUS_NONE
	sol.toggled.connect(func(s):
		var e := _esc()
		e["sol"]["activo"] = s
		if s and str(e["sol"].get("ancla", "espacio")) == "espacio":
			sol_aqui()
		_cambia_escenario())
	caja.add_child(sol)
	_ui["sol"] = sol
	_ui["altura"] = _fila_num(caja, "Altura del sol (°)", -20.0, 90.0, 1.0, func(v):
		_esc()["sol"]["altura"] = v
		_cambia_escenario())
	_ui["rumbo"] = _fila_num(caja, "Rumbo del sol (°)", 0.0, 359.0, 1.0, func(v):
		_esc()["sol"]["rumbo"] = v
		_cambia_escenario())
	_boton(caja, "Medir la hora aquí (punto de referencia)", sol_aqui)
	_ui["nubes"] = _opciones(caja, "Nubes", [["Como estén", -1.0], ["Despejado", 0.0], ["Algunas", 0.35],
		["Nublado", 0.65], ["Cubierto", 1.0]], func(v):
		_esc()["nubes"] = float(v)
		_cambia_escenario())
	_ui["temporal"] = _opciones(caja, "Temporal", [["Como esté", -1.0], ["Sin temporal", 0.0], ["Medio", 0.5], ["Fuerte", 1.0]], func(v):
		_esc()["temporal"] = float(v)
		_cambia_escenario())
	_ui["bandas"] = _opciones(caja, "Bandas de cine", [["Sin bandas", 0.0], ["1,85 : 1", 1.85], ["2 : 1", 2.0], ["2,39 : 1", 2.39]], func(v):
		_esc()["bandas"] = float(v)
		_cambia_escenario())
	var nombres := CheckBox.new()
	nombres.text = "Nombres sobre naves y pilotos"
	nombres.focus_mode = Control.FOCUS_NONE
	nombres.toggled.connect(func(s):
		_esc()["nombres"] = s
		_cambia_escenario())
	caja.add_child(nombres)
	_ui["nombres"] = nombres


# El punto donde se mide la hora: donde esta la camara, en el planeta cercano.
func sol_aqui() -> void:
	var cam: Camera3D = _foto.camara() if _foto else null
	if cam == null:
		return
	var anc := _ancla_aqui()
	var e := _esc()
	e["sol"]["ancla"] = anc
	var m = marco({"tipo": "libre", "ancla": anc})
	if m != null and anc != "espacio":
		var l: Vector3 = (m as Transform3D).affine_inverse() * cam.global_position
		e["sol"]["ref"] = [l.x, l.y, l.z]
		_foto.avisa("La hora del sol se mide aquí", 2.0)
	else:
		_foto.avisa("Fuera de un planeta no hay hora: acércate a uno", 3.0)
	_cambia_escenario()


func _mo() -> Dictionary:
	var p := plano_actual()
	if p.is_empty():
		return {}
	if not (p.get("montaje") is Dictionary):
		p["montaje"] = C.montaje_nuevo()
	return p["montaje"]


func _construye_montaje(caja: VBoxContainer) -> void:
	caja.add_child(_titulo("Montaje del plano"))
	_ui["entra"] = _fila_num(caja, "Fundido de entrada (s)", 0.0, 30.0, 0.1, func(v):
		var m := _mo()
		if not m.is_empty():
			m["entra"] = v)
	_ui["sale"] = _fila_num(caja, "Fundido a negro (s)", 0.0, 30.0, 0.1, func(v):
		var m := _mo()
		if not m.is_empty():
			m["sale"] = v)
	var texto := LineEdit.new()
	texto.placeholder_text = "Texto del rótulo…"
	caja.add_child(texto)
	_ui["rot_texto"] = texto
	var fila := HBoxContainer.new()
	caja.add_child(fila)
	var desde := SpinBox.new()
	desde.min_value = 0.0
	desde.max_value = 600.0
	desde.step = 0.1
	desde.prefix = "de"
	fila.add_child(desde)
	var hasta := SpinBox.new()
	hasta.min_value = 0.0
	hasta.max_value = 600.0
	hasta.step = 0.1
	hasta.value = 3.0
	hasta.prefix = "a"
	fila.add_child(hasta)
	var tam := SpinBox.new()
	tam.min_value = 10
	tam.max_value = 200
	tam.value = 42
	tam.suffix = "px"
	fila.add_child(tam)
	var pos := OptionButton.new()
	for p in [["Abajo", "abajo"], ["Centro", "centro"], ["Arriba", "arriba"], ["Abajo izq.", "abajo_izq"]]:
		pos.add_item(str(p[0]))
		pos.set_item_metadata(pos.item_count - 1, p[1])
	pos.focus_mode = Control.FOCUS_NONE
	caja.add_child(pos)
	_boton(caja, "+ Rótulo", func():
		var m := _mo()
		if m.is_empty() or texto.text.strip_edges() == "":
			return
		(m["rotulos"] as Array).append({"texto": texto.text.strip_edges(), "desde": desde.value, "hasta": maxf(hasta.value, desde.value + 0.2),
			"pos": str(pos.get_item_metadata(pos.selected)), "tam": int(tam.value)})
		texto.text = ""
		_pinta_montaje())
	_rotulos_lista = ItemList.new()
	_rotulos_lista.custom_minimum_size = Vector2(0, 60)
	caja.add_child(_rotulos_lista)
	_boton(caja, "Borrar rótulo", func():
		var m := _mo()
		var sel := _rotulos_lista.get_selected_items()
		if not m.is_empty() and sel.size() > 0 and sel[0] < (m["rotulos"] as Array).size():
			(m["rotulos"] as Array).remove_at(sel[0])
			_pinta_montaje())

	var voz := TextEdit.new()
	voz.placeholder_text = "Voz en off de este plano…"
	voz.custom_minimum_size = Vector2(0, 60)
	voz.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	caja.add_child(voz)
	_ui["voz_texto"] = voz
	var fila_v := HBoxContainer.new()
	caja.add_child(fila_v)
	var voz_id := LineEdit.new()
	voz_id.text = MONTAJE.VOZ_DE_SERIE
	voz_id.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_v.add_child(voz_id)
	_ui["voz_id"] = voz_id
	var voz_desde := SpinBox.new()
	voz_desde.min_value = 0.0
	voz_desde.max_value = 600.0
	voz_desde.step = 0.1
	voz_desde.prefix = "en"
	fila_v.add_child(voz_desde)
	_ui["voz_desde"] = voz_desde
	_voz_estado = Label.new()
	_voz_estado.add_theme_font_size_override("font_size", 11)
	_voz_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_boton(caja, "🎙 Generar voz (F5)", func(): genera_voz(voz.text, voz_id.text, voz_desde.value))
	caja.add_child(_voz_estado)


# Pone la voz en off del plano elegido y pide el audio al F5.
func genera_voz(texto: String, voz_id: String, desde: float, listo: Callable = Callable()) -> void:
	var m := _mo()
	if m.is_empty():
		return
	if texto.strip_edges() == "":
		m["voz"] = {}
		_pinta_montaje()
		return
	var v := {"texto": texto.strip_edges(), "voz": voz_id.strip_edges() if voz_id.strip_edges() != "" else MONTAJE.VOZ_DE_SERIE,
		"desde": desde, "dura": 0.0, "archivo": ""}
	m["voz"] = v
	if _voz_estado:
		_voz_estado.text = "Generando la voz… (5-30 s)"
	montaje.genera_voz(v, func(ok: bool, motivo: String):
		if _voz_estado:
			_voz_estado.text = ("Voz lista: %.1f s" % float(v["dura"])) if ok else motivo
		if listo.is_valid():
			listo.call(ok, motivo))


func _pinta_montaje() -> void:
	if _rotulos_lista == null:
		return
	var m := _mo()
	_rotulos_lista.clear()
	for r in m.get("rotulos", []):
		_rotulos_lista.add_item("%s · %.1f-%.1f s · %s" % [str(r["texto"]).substr(0, 24), float(r["desde"]), float(r["hasta"]), str(r["pos"])])
	(_ui["entra"] as SpinBox).set_value_no_signal(float(m.get("entra", 0.0)))
	(_ui["sale"] as SpinBox).set_value_no_signal(float(m.get("sale", 0.0)))
	var v: Dictionary = m.get("voz", {})
	(_ui["voz_texto"] as TextEdit).text = str(v.get("texto", ""))
	(_ui["voz_desde"] as SpinBox).set_value_no_signal(float(v.get("desde", 0.0)))
	if _voz_estado:
		_voz_estado.text = ("Voz: %.1f s" % float(v["dura"])) if float(v.get("dura", 0.0)) > 0.0 else ""


func _pinta_escenario() -> void:
	if not _ui.has("sol"):
		return
	var e := _esc()
	(_ui["sol"] as CheckBox).set_pressed_no_signal(bool(e["sol"].get("activo", false)))
	(_ui["altura"] as SpinBox).set_value_no_signal(float(e["sol"].get("altura", 25.0)))
	(_ui["rumbo"] as SpinBox).set_value_no_signal(float(e["sol"].get("rumbo", 120.0)))
	(_ui["nombres"] as CheckBox).set_pressed_no_signal(bool(e.get("nombres", false)))
	for k in ["nubes", "temporal", "bandas"]:
		var ob: OptionButton = _ui[k]
		for i in range(ob.item_count):
			if is_equal_approx(float(ob.get_item_metadata(i)), float(e.get(k, -1.0 if k != "bandas" else 0.0))):
				ob.select(i)


func _titulo(texto: String) -> Label:
	var l := Label.new()
	l.text = texto.to_upper()
	l.add_theme_font_size_override("font_size", 12)
	l.modulate = Color(0.55, 0.85, 1.0)
	return l


func _boton(padre: Control, texto: String, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(accion)
	padre.add_child(b)
	return b


func _refresca_objetivos() -> void:
	var antes := str(_objetivo.get_item_metadata(_objetivo.selected)) if _objetivo.item_count > 0 and _objetivo.selected >= 0 else "yo"
	_objetivo.clear()
	_objetivo.add_item("Yo (mi nave o mi piloto)")
	_objetivo.set_item_metadata(0, "yo")
	var cam: Camera3D = _foto.camara() if _foto else null
	if _main != null and "active_ships" in _main and cam != null:
		var cerca: Array = []
		for id in _main.active_ships:
			var n = _main.active_ships[id]
			if not is_instance_valid(n) or not (str(n.get("entity_type")) in ["ship", "npc"]):
				continue
			var d: float = (n as Node3D).global_position.distance_to(cam.global_position)
			if d < 5000.0:
				var lbl = n.get("name_label")
				var texto: String = (lbl as Label3D).text if lbl is Label3D and (lbl as Label3D).text != "" else str(id)
				cerca.append([d, str(id), "%s (%d m)" % [texto, int(d)]])
		cerca.sort_custom(func(a, b): return a[0] < b[0])
		for c in cerca.slice(0, 20):
			_objetivo.add_item(str(c[2]))
			_objetivo.set_item_metadata(_objetivo.item_count - 1, str(c[1]))
	var tm: Array = animatica.get("tomas", [])
	for k in range(tm.size()):
		for id in tm[k]["actores"]:
			_objetivo.add_item("🎞 %s: %s" % [str(tm[k]["nombre"]), str(tm[k]["actores"][id].get("nombre", id))])
			_objetivo.set_item_metadata(_objetivo.item_count - 1, "toma:%d:%s" % [k, id])
	for i in range(_objetivo.item_count):
		if str(_objetivo.get_item_metadata(i)) == antes:
			_objetivo.select(i)


func _pinta() -> void:
	if _lista_planos == null:
		return
	_lista_planos.clear()
	var planos: Array = animatica["planos"]
	for i in range(planos.size()):
		var p: Dictionary = planos[i]
		var icono: String = {"libre": "🎥", "seguir": "🚀", "orbita": "🔄"}.get(str(p["tipo"]), "·")
		_lista_planos.add_item("%d. %s %s · %.1f s%s" % [i + 1, icono, str(p["tipo"]), C.duracion(p),
			("" if str(p["tipo"]) == "orbita" else " · %d puntos" % (p["puntos"] as Array).size())])
	if plano_i >= 0 and plano_i < planos.size():
		_lista_planos.select(plano_i)
	var p := plano_actual()
	_suave.set_pressed_no_signal(bool(p.get("suave", false)))
	_caja_orbita.visible = not p.is_empty() and str(p["tipo"]) == "orbita"
	_fila_duracion.visible = not p.is_empty() and (str(p["tipo"]) == "orbita" or (str(p["tipo"]) == "seguir" and (p["puntos"] as Array).is_empty()))
	if _fila_duracion.visible:
		_orb["duracion"].set_value_no_signal(float(p.get("duracion", 3.0)))
	_caja_seguir.visible = not p.is_empty() and str(p["tipo"]) == "seguir" and (p["puntos"] as Array).is_empty()
	if _caja_seguir.visible:
		var o := C.seguir_de(p)
		for k in _seg:
			(_seg[k] as SpinBox).set_value_no_signal(float(o[k]))
		_seg_nivelado.set_pressed_no_signal(bool(o["nivelado"]))
	if _caja_orbita.visible:
		for k in _orb:
			var v = p["orbita"].get(k, null) if k != "duracion" else p.get("duracion", 8.0)
			if v != null:
				(_orb[k] as SpinBox).set_value_no_signal(float(v))
	_lista_puntos.clear()
	for k in range((p.get("puntos", []) as Array).size()):
		var pt: Dictionary = p["puntos"][k]
		_lista_puntos.add_item("Punto %d · %.1f s · %d°" % [k + 1, float(pt["t"]), int(float(pt.get("fov", 70)))])
	_pinta_punto()
	_pinta_tomas()
	_pinta_montaje()
	_pinta_escenario()
	_pinta_total()


func _pinta_punto() -> void:
	var p := plano_actual()
	if not p.is_empty() and punto_i >= 0 and punto_i < (p["puntos"] as Array).size():
		_lista_puntos.select(punto_i)
		_t_punto.set_value_no_signal(float(p["puntos"][punto_i]["t"]))
		# Al elegir un punto, los actores se ponen en su instante.
		if not (animatica.get("tomas", []) as Array).is_empty() and _modo == "":
			pon_escena(inicio_plano(plano_i) + float(p["puntos"][punto_i]["t"]))


func _pinta_tomas() -> void:
	if _lista_tomas == null:
		return
	_lista_tomas.clear()
	var tm: Array = animatica.get("tomas", [])
	for k in range(tm.size()):
		var t: Dictionary = tm[k]
		_lista_tomas.add_item("%s · %d actores · %.1f s desde %.1f s" % [str(t["nombre"]), (t["actores"] as Dictionary).size(),
			C.duracion_toma(t), float(t.get("inicio", 0.0))])
	if toma_i >= 0 and toma_i < tm.size():
		_lista_tomas.select(toma_i)
		_inicio_toma.set_value_no_signal(float(tm[toma_i].get("inicio", 0.0)))
	_escena.max_value = maxf(maxf(C.duracion_total(animatica), TOMAS.fin_de_tomas(animatica)), 1.0)


func _pinta_total() -> void:
	_tiempo_total.text = "%d planos · %.1f s en total" % [(animatica["planos"] as Array).size(), C.duracion_total(animatica)]
