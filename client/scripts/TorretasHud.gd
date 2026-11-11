extends Control

# ============================================================
#  HUD DE LAS TORRETAS (Y LA VOZ DEL CONSEJO)
#
#  Las torretas las maneja la IA de a bordo (server/torretas.js); el piloto
#  pone la nave. Esto le enseña lo que necesita para ponerla bien:
#
#    - VISTA DESDE POPA: un circulo con la nave en el centro. La mitad de
#      arriba es lo que ve la dorsal; la de abajo, la ventral; la franja del
#      medio (a la altura de las alas) es donde las dos tienen angulo. El
#      blanco principal es un punto: relleno si esta por delante, hueco si
#      esta por detras. Meterlo en la franja es el juego.
#    - El estado de cada torreta (fuego, busca, sin angulo, seguro, recogida),
#      el modo (libre / fijado / alto, Mayus+F5) y el aviso de MODO COMBATE.
#    - EL CONSEJO de la IA en una linea («Levante el ala de estribor»), y su
#      voz: frases grabadas en el cliente (client/tools/graba_avisos_ia.js,
#      claves tor_*), porque un consejo de maniobra no puede esperar a F5.
#
#  Solo aparece con algo que contar: un blanco, el modo combate o las
#  torretas disparando.
# ============================================================

const COL := Color(0.45, 0.95, 0.9, 0.95)
const COL_TENUE := Color(0.45, 0.95, 0.9, 0.3)
const COL_AVISO := Color(1.0, 0.72, 0.25, 0.95)
const COL_FUEGO := Color(1.0, 0.45, 0.2, 0.95)
const COL_BIEN := Color(0.42, 0.95, 0.52, 0.95)
const COL_FONDO := Color(0.02, 0.06, 0.07, 0.6)
const ANCHO := 250.0
const ALTO := 272.0
const RADIO := 62.0
# Lo que baja cada torreta por debajo de su plano (°): server/torretas.js.
const BAJA_PLANO := 8.0

const TEXTO := {
	"bien": "Así. Las dos torretas tienen ángulo",
	"levanta_ala": "Levante el ala de %s",
	"baja_ala": "Baje el ala de %s",
	"alabee": "Alabee: póngamelo de costado",
	"gire": "Gire: póngamelo de costado",
	"morro": "Lo tiene delante: dispare usted",
	"seguro": "Armas en seguro [F5]",
	"lejos": "Fuera de alcance",
	"quieto": "Estabilice la nave: no acierto",
}
const ESTADO := {
	"fuego": ["FUEGO", COL_FUEGO], "busca": ["APUNTA", COL_AVISO], "sin_angulo": ["SIN ÁNGULO", COL_TENUE],
	"seguro": ["SEGURO", COL_AVISO], "recogida": ["RECOGIDA", COL_TENUE], "reposo": ["EN REPOSO", COL_TENUE],
}
const MODO := {"libre": "FUEGO LIBRE", "fijado": "SOLO FIJADOS", "alto": "ALTO EL FUEGO"}
# La voz: cuanto tiene que durar un consejo antes de decirlo (s), y cada
# cuanto puede repetirse el mismo (s).
const ASENTADO := 1.2
const ESPERA := {"bien": 30.0, "levanta_ala": 8.0, "baja_ala": 8.0, "alabee": 10.0, "gire": 10.0,
	"morro": 18.0, "seguro": 20.0, "lejos": 45.0, "quieto": 16.0}

var main_node: Node = null
var _fuente: Font = null
var _est: Dictionary = {}
var _alfa := 0.0
var _consejo := ""
var _consejo_t := 0.0
var _dicho := ""
var _reloj := 0.0
var _siguiente: Dictionary = {}
# Para los bancos: la ultima clave dicha.
var ultimo := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fuente = ThemeDB.fallback_font
	_fuente = UIStyle.FUENTE_PANTALLA


func _nave() -> Node:
	return main_node.get("local_ship_node") if main_node != null else null


func _process(delta: float) -> void:
	_reloj += delta
	var nave = _nave()
	_est = {}
	if nave != null and is_instance_valid(nave):
		var e = nave.get("torretas_estado")
		if e is Dictionary:
			_est = e
	var hay := not _est.is_empty() and (_est.get("blanco") != null or bool(_est.get("combate", false)) \
		or _algun_fuego())
	_alfa = move_toward(_alfa, 1.0 if hay else 0.0, delta * 3.0)
	_voz(delta)
	queue_redraw()


func _algun_fuego() -> bool:
	for t in _est.get("t", []):
		if t is Dictionary and str(t.get("estado", "")) == "fuego":
			return true
	return false


# La voz del consejo: cuando lleva un rato puesto, y sin repetirse.
func _voz(delta: float) -> void:
	var c = _est.get("consejo", null)
	var clave := ""
	if c is Dictionary and _alfa > 0.5:
		clave = str(c.get("c", ""))
		if clave in ["levanta_ala", "baja_ala"]:
			clave += "_" + str(c.get("lado", "estribor"))
	if clave != _consejo:
		_consejo = clave
		_consejo_t = 0.0
		return
	_consejo_t += delta
	if clave == "" or clave == _dicho or _consejo_t < ASENTADO:
		return
	var base := clave.trim_suffix("_estribor").trim_suffix("_babor")
	if _reloj < float(_siguiente.get(clave, 0.0)):
		return
	var ia := get_tree().get_first_node_in_group("ia_nave")
	if ia == null or not ia.has_method("aviso_local"):
		return
	_siguiente[clave] = _reloj + float(ESPERA.get(base, 10.0))
	_dicho = clave
	ultimo = "tor_" + clave
	ia.aviso_local("tor_" + clave, base in ["seguro", "levanta_ala", "baja_ala", "quieto"])


func _draw() -> void:
	if _alfa <= 0.01 or _est.is_empty():
		return
	var a := _alfa
	var o := Vector2(size.x - ANCHO - 24.0, size.y * 0.5 - ALTO * 0.5 + 40.0)
	draw_rect(Rect2(o, Vector2(ANCHO, ALTO)), Color(COL_FONDO, COL_FONDO.a * a))
	draw_rect(Rect2(o, Vector2(ANCHO, ALTO)), Color(COL_TENUE, COL_TENUE.a * a), false, 1.0)
	# Cabecera: modo y modo combate.
	var modo := str(_est.get("modo", "libre"))
	_txt(o + Vector2(10, 20), "TORRETAS · IA", 15, Color(COL, a))
	_txt(o + Vector2(ANCHO - 10, 20), MODO.get(modo, modo.to_upper()) + tr("  [Mayús+F5]"), 12,
		Color(COL_AVISO if modo != "libre" else COL_TENUE, a), true)
	if bool(_est.get("combate", false)):
		var parpadeo := 0.65 + 0.35 * sin(_reloj * 6.0)
		_txt(o + Vector2(10, 38), "MODO COMBATE", 13, Color(COL_FUEGO, a * parpadeo))

	# Vista desde popa.
	var c := o + Vector2(ANCHO * 0.5, 50.0 + RADIO + 6.0)
	var franja := tan(deg_to_rad(Ajustes.f("torreta_baja_plano", BAJA_PLANO))) * RADIO
	# Las dos medias esferas y la franja de las dos.
	draw_arc(c, RADIO, PI, TAU, 40, Color(COL_TENUE, a), 2.0, true)
	draw_arc(c, RADIO, 0.0, PI, 40, Color(COL_TENUE, a), 2.0, true)
	draw_rect(Rect2(c - Vector2(RADIO, franja), Vector2(RADIO * 2.0, franja * 2.0)), Color(COL_BIEN, 0.16 * a))
	_txt(c + Vector2(0, -RADIO - 4), "DORSAL", 11, Color(COL_TENUE, a), false, true)
	_txt(c + Vector2(0, RADIO + 14), "VENTRAL", 11, Color(COL_TENUE, a), false, true)
	_txt(c + Vector2(-RADIO - 6, 4), "B", 11, Color(COL_TENUE, a), true)
	_txt(c + Vector2(RADIO + 6, 4), "E", 11, Color(COL_TENUE, a))
	# La nave vista desde popa: casco, alas y gondolas.
	var cn := Color(COL, 0.85 * a)
	draw_line(c + Vector2(-26, 2), c + Vector2(26, 2), cn, 2.0, true)
	draw_rect(Rect2(c + Vector2(-5, -6), Vector2(10, 10)), cn, false, 1.5)
	draw_rect(Rect2(c + Vector2(-18, -3), Vector2(6, 7)), cn, false, 1.2)
	draw_rect(Rect2(c + Vector2(12, -3), Vector2(6, 7)), cn, false, 1.2)
	# Cada torreta: su punto con el color de su estado.
	var ts: Array = _est.get("t", [])
	for i in ts.size():
		var t: Dictionary = ts[i]
		var e: Array = ESTADO.get(str(t.get("estado", "")), ["", COL_TENUE])
		var p := c + Vector2(0, -9) if str(t.get("id", "")) == "dorsal" else c + Vector2(0, 8)
		draw_circle(p, 3.0, Color(e[1], a))
		var fila := o + Vector2(14, ALTO - 58 + i * 16)
		_txt(fila, str(t.get("id", "")).to_upper(), 12, Color(COL_TENUE, a))
		_txt(fila + Vector2(84, 0), str(e[0]), 12, Color(e[1], a))

	# El blanco principal.
	var b = _est.get("blanco", null)
	if b is Dictionary:
		var d: Array = b.get("d", [0, 0, 1])
		var r := float(d[0])
		var u := float(d[1])
		var f := float(d[2])
		var q := c + Vector2(r, -u) * RADIO
		var col_b := COL_FUEGO
		if f >= 0.0:
			draw_circle(q, 5.0, Color(col_b, a))
		else:
			draw_arc(q, 5.0, 0.0, TAU, 16, Color(col_b, a), 2.0, true)
		_txt(q + Vector2(8, -6), tr("%d m") % int(b.get("dist", 0)), 11, Color(col_b, a))

	# El consejo.
	var cj = _est.get("consejo", null)
	if cj is Dictionary:
		var k := str(cj.get("c", ""))
		var txt := tr(str(TEXTO.get(k, "")))
		if "%s" in txt:
			txt = txt % tr(str(cj.get("lado", "")))
		var col := COL_BIEN if k == "bien" else COL_AVISO
		_txt(o + Vector2(ANCHO * 0.5, ALTO - 12), txt, 14, Color(col, a), false, true)


func _txt(p: Vector2, s: String, tam: int, col: Color, derecha := false, centro := false) -> void:
	var ancho := _fuente.get_string_size(tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var x := p.x - ancho if derecha else (p.x - ancho * 0.5 if centro else p.x)
	draw_string(_fuente, Vector2(x, p.y), tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, tam, col)
