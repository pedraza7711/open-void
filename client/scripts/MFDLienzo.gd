extends Control

# ============================================================
#  PANTALLA MULTIFUNCION (MFD) DE LA CABINA DE LA FREELANCER
#
#  Lo que se dibuja dentro de una de las pantallas de verdad del modelo
#  (ver CabinaFreelancer.gd). A diferencia de AvionicaLienzo -256 pixeles
#  de fosforo, pensado para las naves con cabina de mentira-, esto es un
#  lienzo de ALTA DEFINICION: 1024 de ancho en las grandes, filtrado, con
#  letra de verdad. Tiene que leerse sentado a metro y medio, que es donde
#  esta.
#
#  CADA PANTALLA TIENE SUS PAGINAS, con pestañas arriba. Todo lo que antes
#  estaba en los paneles del HUD (vision general, bodega, condensador,
#  modulos, estado) vive ahora aqui, repartido por lo que es:
#
#    piloto     VUELO (horizonte, cintas, rumbo) · IFCS (todos sus mandos)
#               · CÁMARA (la ventral, para bajar centrado: CamaraAterrizaje)
#    nav        RADAR · CONTACTOS (fijar y actuar sobre el objetivo) · DESTINOS
#               · MAPA (relieve con el rumbo arriba, ciudades, pasillo, destino)
#               · SONAR (pesca: los cardumenes y si la red esta pescando)
#               · GAS (dentro de un gigante gaseoso: profundidad, sifon y presion)
#    sistemas   ESTADO (integridad, armas, escaner) · CONTROLES (luces,
#               rampa, puerta, aviónica: lo mismo que los interruptores)
#               · CUADRO (disyuntores y prioridades del cuadro electrico)
#    avisos     AVISOS · REGISTRO (los mensajes que antes ensuciaban el HUD) · RADIO
#    carga      BODEGA (m3, peso, mineral) · CAJAS · PASAJE (la camara del
#               pasaje con los viajeros sentados y su confort)
#    contratos  CONTRATOS · EVENTOS (los abiertos del sistema, con rumbo)
#
#  LOS BOTONES SE APUNTAN MIENTRAS SE DIBUJAN (como en AvionicaLienzo): lo
#  que se ve y lo que se puede pulsar no pueden desincronizarse. Un boton
#  que no se puede usar ahora se dibuja apagado y no entra en la lista.
#
#  Todo se mide en U = 1% del alto del lienzo, asi que el mismo dibujo vale
#  para las pantallas grandes, las alargadas de los lados y las pequeñas.
# ============================================================

const FONDO := Color(0.012, 0.025, 0.04)
const FONDO_2 := Color(0.03, 0.06, 0.09)
const REJILLA := Color(0.09, 0.18, 0.24)
const CIAN := Color(0.45, 0.92, 1.0)
const CIAN_FLOJO := Color(0.24, 0.50, 0.60)
const BLANCO := Color(0.93, 0.97, 1.0)
const GRIS := Color(0.55, 0.64, 0.72)
const AMBAR := Color(1.0, 0.72, 0.2)
const ROJO := Color(1.0, 0.34, 0.26)
const VERDE := Color(0.42, 0.95, 0.52)
const ROSA := Color(1.0, 0.52, 0.86)   # tu casa en DESTINOS
const CIELO := Color(0.07, 0.20, 0.36)
const TIERRA := Color(0.26, 0.17, 0.08)

const PAGINAS := {
	"piloto": ["VUELO", "IFCS", "CÁMARA"],
	"nav": ["RADAR", "CONTACTOS", "DESTINOS", "MAPA", "SONAR", "GAS"],
	"sistemas": ["ESTADO", "CONTROLES", "CUADRO"],
	"avisos": ["AVISOS", "REGISTRO", "RADIO"],
	"carga": ["BODEGA", "CAJAS", "PASAJE"],
	"contratos": ["CONTRATOS", "EVENTOS"],
}

# Zoom del radar: por cuanto se multiplica el alcance que manda la nave.
const ZOOM_RADAR := [0.25, 0.5, 1.0, 2.0]
# Lo que dura el arranque al encender la avionica.
const ARRANQUE := 1.6

# Que pantalla es (ver PAGINAS).
var modo: String = "piloto"
var pagina: int = 0
# Estado de la nave: lo rellena Avionica cada fotograma.
var datos: Dictionary = {}
# Botones dibujados en ESTE fotograma, en pixeles del lienzo.
var botones: Array = []
var senalado: String = ""
# Donde apunta el piloto dentro de esta pantalla (pixeles), o fuera.
var puntero: Vector2 = Vector2(-1, -1)

var _fuente: Font
var _negrita: Font
var _u: float = 1.0
var _desde := {}          # primera fila visible de cada lista
var _zoom := 2
var _encendida_antes := true
var _arranque := 0.0

# El SONAR de pesca: alcance (m), lo que dice cada estado del servidor
# (server/juego/bucle.js, bloque 1c) y los numeros de la red, los mismos que alli.
const SONAR_RANGO := 1500.0
const SONAR_CABLE := 25.0
const SONAR_VEL := [15.0, 45.0]
const SONAR_PAIRO_VEL := 4.0
const SONAR_ESTADOS := {
	"pescando": ["PESCANDO", "Red en el agua: mantén rumbo y velocidad"],
	"pairo": ["AL PAIRO", "Red echada a mano: más lento, sin pilotar"],
	"alto": ["MUY ALTO", "El cable no llega: baja a menos de 25 m"],
	"lento": ["MUY LENTO", "La red se hunde: mínimo 15 m/s"],
	"rapido": ["MUY RÁPIDO", "La red se rompe: máximo 45 m/s"],
	"fuera": ["SIN BANCO", "Busca un cardumen en el sonar"],
	"posada": ["EN TIERRA", "Despega o amariza sobre el mar"],
	"llena": ["BODEGA LLENA", "Vende o descarga antes de seguir"],
}
# Cambia sola a la pagina SONAR al acercarse a un banco con la red (una vez
# por banco: si el piloto se va a otra pagina, se le deja).
var _sonar_auto := false

# La pagina GAS: los numeros de server/gas.js, los mismos que alli.
const GAS_FONDO := 1600.0
const GAS_MIN := 40.0
const GAS_HELIO := 700.0
const GAS_VEL := 70.0
const GAS_ESTADOS := {
	"recogiendo": ["RECOGIENDO", "Sifón abierto: mantén la velocidad baja"],
	"rapido": ["MUY RÁPIDO", "La toma se ahoga: máximo 70 m/s"],
	"somero": ["POCO HONDO", "Aún no hay gas: baja de 40 m"],
	"llena": ["BODEGA LLENA", "Sube y vende en una refinería o un astillero"],
	"sin_sifon": ["SIN SIFÓN", "Se monta en las refinerías de gas"],
}
# Igual que el sonar: al entrar en las nubes, una vez.
var _gas_auto := false

# La pagina CAMARA se pone sola al bajar con el tren fuera cerca del suelo
# (una vez por descenso) y, al posarse, se vuelve a la que hubiera.
const CAMARA_AUTO_ALTURA := 120.0
var _camara_auto := false
var _camara_antes := 0

# Anillo de calentamiento de los motores (ShipController.MOTOR_CALENTAMIENTO):
# progreso real, en `datos`; aqui solo el destello de "listos" al llegar a 1.
const MOTOR_FLASH := 1.5
var _motor_progreso_antes := 1.0
var _motor_listo_flash := 0.0


func _ready() -> void:
	# Rajdhani, incluida en el juego (UIStyle): condensada como la
	# Bahnschrift que se pedia al sistema y que fuera de Windows no estaba.
	_fuente = UIStyle.FUENTE_PANTALLA
	_negrita = UIStyle.FUENTE_PANTALLA_NEGRITA


func paginas() -> Array:
	return PAGINAS.get(modo, ["?"])


# Lo que se resuelve DENTRO de la pantalla (cambiar de pagina, bajar una
# lista, el zoom del radar). Devuelve si era suyo; si no, el id sube a
# quien sabe que hacer con el (ShipController).
func pulsa(id: String) -> bool:
	if id.begins_with("tab:"):
		pagina = clampi(int(id.substr(4)), 0, paginas().size() - 1)
		queue_redraw()
		return true
	if id.begins_with("lista+:") or id.begins_with("lista-:"):
		var k := id.substr(7)
		_desde[k] = maxi(0, int(_desde.get(k, 0)) + (1 if id.begins_with("lista+") else -1) * 3)
		queue_redraw()
		return true
	if id.begins_with("rad:"):
		var radio := get_tree().get_first_node_in_group("radio")
		if radio:
			match id:
				"rad:alterna": radio.alterna()
				"rad:vol+": radio.sube(3.0)
				"rad:vol-": radio.sube(-3.0)
		queue_redraw()
		return true
	if id == "ref:refinar" or id == "ref:purgar":
		var red := _red()
		if red != null:
			red.call("send_refinar" if id == "ref:refinar" else "send_refineria_purga")
		queue_redraw()
		return true
	if id.begins_with("dis:") or id.begins_with("pri:"):
		var red := _red()
		if red != null:
			if id.begins_with("dis:"):
				var lid := id.substr(4)
				red.send_json({"type": "c_cuadro", "disyuntor": lid, "abierto": not _abierto(lid)})
			else:
				var partes := id.substr(4).split("|")
				red.send_json({"type": "c_cuadro", "prioridad": partes[0], "valor": int(partes[1])})
		queue_redraw()
		return true
	if id == "torre":
		var torre := get_tree().get_first_node_in_group("torre")
		if torre:
			torre.llama()
		return true
	if id == "mzoom+" or id == "mzoom-":
		var mapa := get_tree().get_first_node_in_group("mapa_movil")
		if mapa:
			mapa.acerca(-1 if id == "mzoom+" else 1)
		queue_redraw()
		return true
	if id == "zoom+":
		_zoom = maxi(0, _zoom - 1)
		return true
	if id == "zoom-":
		_zoom = mini(ZOOM_RADAR.size() - 1, _zoom + 1)
		return true
	return false


# La rueda del raton sobre la pantalla: baja (1) o sube (-1) la lista de la
# pagina que se ve, si tiene.
func rueda(dir: int) -> void:
	var clave := str(paginas()[clampi(pagina, 0, paginas().size() - 1)]).to_lower()
	_desde[clave] = maxi(0, int(_desde.get(clave, 0)) + dir)
	queue_redraw()


func _process(delta: float) -> void:
	if _arranque > 0.0:
		_arranque = maxf(0.0, _arranque - delta)
	var prog := float(datos.get("motores_progreso", 1.0))
	if prog >= 1.0 and _motor_progreso_antes < 1.0:
		_motor_listo_flash = MOTOR_FLASH
	_motor_progreso_antes = prog
	if _motor_listo_flash > 0.0:
		_motor_listo_flash = maxf(0.0, _motor_listo_flash - delta)
	if modo == "piloto":
		var alt := float(datos.get("altura", 9999.0))
		var posada := bool(datos.get("posada", false))
		var cam := paginas().find("CÁMARA")
		if not _camara_auto and not posada and bool(datos.get("tren", false)) 				and alt < CAMARA_AUTO_ALTURA and float(datos.get("vvert", 0.0)) < -0.5:
			_camara_auto = true
			_camara_antes = pagina
			pagina = cam
			queue_redraw()
		elif _camara_auto and (posada or alt > CAMARA_AUTO_ALTURA * 2.0):
			_camara_auto = false
			if posada and pagina == cam:
				pagina = _camara_antes
				queue_redraw()
	if modo == "nav":
		var cerca := 99999.0
		for b in datos.get("sonar", []):
			cerca = minf(cerca, float(b.get("dist", 99999.0)))
		var con_red := bool(datos.get("red", false)) and float(datos.get("altura", 9999.0)) < 150.0
		if con_red and cerca < 700.0 and not _sonar_auto:
			_sonar_auto = true
			pagina = paginas().find("SONAR")
			queue_redraw()
		elif cerca > SONAR_RANGO:
			_sonar_auto = false
		var hondo := float(datos.get("gas_prof", 0.0))
		if hondo > 5.0 and not _gas_auto:
			_gas_auto = true
			pagina = paginas().find("GAS")
			queue_redraw()
		elif hondo <= 0.0:
			_gas_auto = false


func _draw() -> void:
	_u = size.y / 100.0
	botones.clear()
	draw_rect(Rect2(Vector2.ZERO, size), FONDO, true)
	var encendida := bool(datos.get("avionica", true))
	if encendida and not _encendida_antes:
		_arranque = ARRANQUE
	_encendida_antes = encendida
	if not encendida:
		# Apagada de verdad: negra, sin botones. Se enciende con el
		# interruptor de la consola.
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.004, 0.006, 0.008), true)
		return
	if _arranque > 0.0:
		_dibuja_arranque()
		return
	var motor_prog := float(datos.get("motores_progreso", 1.0))
	if bool(datos.get("motores", true)) and (motor_prog < 1.0 or _motor_listo_flash > 0.0):
		_dibuja_motor_arranque(motor_prog)
		return
	var cuerpo := _dibuja_pestanas()
	var pag: String = paginas()[clampi(pagina, 0, paginas().size() - 1)]
	match pag:
		"VUELO": _vuelo(cuerpo)
		"IFCS": _ifcs(cuerpo)
		"CÁMARA": _camara(cuerpo)
		"RADAR": _radar(cuerpo)
		"CONTACTOS": _contactos(cuerpo)
		"DESTINOS": _destinos(cuerpo)
		"MAPA": _mapa(cuerpo)
		"SONAR": _sonar(cuerpo)
		"GAS": _gas(cuerpo)
		"ESTADO": _estado(cuerpo)
		"CONTROLES": _controles(cuerpo)
		"CUADRO": _cuadro(cuerpo)
		"AVISOS": _avisos(cuerpo)
		"REGISTRO": _registro(cuerpo)
		"RADIO": _radio(cuerpo)
		"BODEGA": _bodega(cuerpo)
		"CAJAS": _cajas(cuerpo)
		"PASAJE": _pasaje(cuerpo)
		"CONTRATOS": _contratos(cuerpo)
		"EVENTOS": _eventos(cuerpo)
	# Un marco fino alrededor: el borde del cristal.
	draw_rect(Rect2(Vector2.ZERO, size).grow(-0.5 * _u), REJILLA, false, maxf(1.0, 0.3 * _u))
	if puntero.x >= 0.0:
		draw_arc(puntero, 1.4 * _u, 0.0, TAU, 20, Color(BLANCO, 0.8), maxf(1.0, 0.35 * _u), true)


# ------------------------------------------------------------
#  Utilidades
# ------------------------------------------------------------

func U(v: float) -> float:
	return v * _u


func _t(pos: Vector2, s: String, tam: float, col: Color = BLANCO, negrita := false) -> void:
	draw_string(_negrita if negrita else _fuente, pos, tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, int(U(tam)), col)


func _ancho(s: String, tam: float, negrita := false) -> float:
	return (_negrita if negrita else _fuente).get_string_size(tr(s), HORIZONTAL_ALIGNMENT_LEFT, -1, int(U(tam))).x


func _t_der(x: float, y: float, s: String, tam: float, col: Color = BLANCO, negrita := false) -> void:
	_t(Vector2(x - _ancho(s, tam, negrita), y), s, tam, col, negrita)


func _t_centro(x: float, y: float, s: String, tam: float, col: Color = BLANCO, negrita := false) -> void:
	_t(Vector2(x - _ancho(s, tam, negrita) * 0.5, y), s, tam, col, negrita)


# Recorta un texto al ancho dado, con puntos suspensivos.
func _cabe(s: String, tam: float, ancho: float) -> String:
	if _ancho(s, tam) <= ancho:
		return s
	var r := s
	while r.length() > 1 and _ancho(r + "…", tam) > ancho:
		r = r.substr(0, r.length() - 1)
	return r + "…"


func _linea(a: Vector2, b: Vector2, col: Color, grosor := 0.25) -> void:
	draw_line(a, b, col, maxf(1.0, U(grosor)), true)


func _marco(r: Rect2, col: Color, grosor := 0.25) -> void:
	draw_rect(r, col, false, maxf(1.0, U(grosor)))


func _barra(r: Rect2, f: float, col: Color) -> void:
	draw_rect(r, FONDO_2, true)
	var ff := clampf(f, 0.0, 1.0)
	if ff > 0.0:
		draw_rect(Rect2(r.position, Vector2(r.size.x * ff, r.size.y)), col, true)
	_marco(r, CIAN_FLOJO, 0.2)


# Un boton: se dibuja y se apunta. `encendido` es un interruptor que esta
# puesto (se pinta relleno); `activo`, si se puede pulsar ahora.
func _boton(r: Rect2, id: String, etiqueta: String, activo := true, encendido := false,
		col: Color = CIAN, tam := 0.0) -> void:
	var c := col if activo else CIAN_FLOJO
	var encima := activo and senalado == id
	var fondo := FONDO_2
	if encendido:
		fondo = Color(c, 0.28)
	if encima:
		fondo = Color(c, 0.55)
	draw_rect(r, fondo, true)
	_marco(r, c if (activo or encendido) else REJILLA, 0.35 if encima else 0.25)
	var t: float = tam if tam > 0.0 else minf(r.size.y / _u * 0.42, 6.0)
	var txt := _cabe(etiqueta, t, r.size.x - U(1.5))
	_t_centro(r.get_center().x, r.get_center().y + U(t) * 0.36, txt, t,
		BLANCO if (encima or encendido) else c, encendido)
	if activo:
		botones.append({"id": id, "rect": r})


# Pestañas de pagina. Devuelve el rectangulo que queda para el contenido.
func _dibuja_pestanas() -> Rect2:
	var ps := paginas()
	var alto := U(12.0)
	draw_rect(Rect2(0, 0, size.x, alto), FONDO_2, true)
	_linea(Vector2(0, alto), Vector2(size.x, alto), CIAN_FLOJO, 0.3)
	var reloj := str(datos.get("hora", ""))
	var ancho_reloj := _ancho(reloj, 5.0) + U(3.0) if reloj != "" else 0.0
	if reloj != "":
		_t_der(size.x - U(1.5), alto * 0.5 + U(1.9), reloj, 5.0, GRIS)
	if ps.size() == 1:
		_t(Vector2(U(2.0), alto * 0.5 + U(2.3)), str(ps[0]), 6.5, CIAN, true)
		return Rect2(0, alto, size.x, size.y - alto)
	var ancho := (size.x - ancho_reloj) / ps.size()
	for i in ps.size():
		var r := Rect2(i * ancho + U(0.6), U(1.0), ancho - U(1.2), alto - U(1.6))
		var activa := i == pagina
		var id := tr("tab:%d") % i
		var encima := senalado == id
		if activa:
			draw_rect(r, Color(CIAN, 0.22), true)
			_linea(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), CIAN, 0.8)
		elif encima:
			draw_rect(r, Color(CIAN, 0.12), true)
		var tam := minf(6.0, (r.size.x / _u) / maxf(1.0, str(ps[i]).length()) * 1.6)
		_t_centro(r.get_center().x, r.get_center().y + U(tam) * 0.36, str(ps[i]), tam,
			BLANCO if activa else (CIAN if encima else GRIS), activa)
		if not activa:
			botones.append({"id": id, "rect": r})
	return Rect2(0, alto, size.x, size.y - alto)


func _dibuja_arranque() -> void:
	var f := 1.0 - _arranque / ARRANQUE
	_t_centro(size.x * 0.5, size.y * 0.42, "CENDAL LABORER", 9.0, CIAN, true)
	_t_centro(size.x * 0.5, size.y * 0.54, tr("SISTEMA MULTIFUNCIÓN · ") + modo.to_upper(), 5.0, GRIS)
	var r := Rect2(size.x * 0.25, size.y * 0.64, size.x * 0.5, U(2.5))
	_barra(r, f, CIAN)


# El calentamiento de los motores, a toda pantalla como el arranque de la
# avionica: recien encendidos tardan (ShipController.MOTOR_CALENTAMIENTO,
# 5 s) en darse por optimos para despegar, y hasta entonces la pantalla es
# SOLO esto (sin botones, como _dibuja_arranque). El anillo se cierra en
# el sentido del reloj y, al llegar a 1, se queda un momento en verde con
# "LISTOS" antes de devolver la pantalla a su pagina.
func _dibuja_motor_arranque(prog: float) -> void:
	var listo := prog >= 1.0
	var col := VERDE if listo else AMBAR
	var centro := Vector2(size.x * 0.5, size.y * 0.44)
	var radio := minf(size.x, size.y) * 0.15
	draw_arc(centro, radio, 0.0, TAU, 56, REJILLA, maxf(1.5, U(0.6)), true)
	draw_arc(centro, radio, -PI * 0.5, -PI * 0.5 + TAU * clampf(prog, 0.0, 1.0), 56, col, maxf(2.0, U(1.0)), true)
	_t_centro(centro.x, centro.y + U(2.8), "LISTOS" if listo else tr("%d%%") % int(prog * 100.0), 10.0, col, true)
	_t_centro(size.x * 0.5, centro.y + radio + U(10.0),
		"MOTORES LISTOS PARA DESPEGAR" if listo else "CALENTANDO MOTORES", 5.5, col if listo else GRIS, listo)


# Una lista con desplazamiento: dibuja las filas que caben y las flechas
# para bajar y subir. `fila` pinta una en su rectangulo.
func _lista(clave: String, r: Rect2, elementos: Array, alto_fila: float, fila: Callable) -> void:
	var caben := maxi(1, int(r.size.y / alto_fila))
	var total := elementos.size()
	var desde := clampi(int(_desde.get(clave, 0)), 0, maxi(0, total - caben))
	_desde[clave] = desde
	var con_flechas := total > caben
	var ancho := r.size.x - (U(9.0) if con_flechas else 0.0)
	for i in range(desde, mini(total, desde + caben)):
		var fr := Rect2(r.position.x, r.position.y + (i - desde) * alto_fila, ancho, alto_fila - U(0.8))
		fila.call(fr, elementos[i], i)
	if con_flechas:
		var x := r.end.x - U(8.0)
		_boton(Rect2(x, r.position.y, U(8.0), U(10.0)), "lista-:" + clave, "▲", desde > 0)
		_boton(Rect2(x, r.end.y - U(10.0), U(8.0), U(10.0)), tr("lista+:") + clave, "▼", desde + caben < total)
		_t_centro(x + U(4.0), r.get_center().y + U(1.5), tr("%d/%d") % [mini(total, desde + caben), total], 3.8, GRIS)


# ------------------------------------------------------------
#  PILOTO · VUELO
# ------------------------------------------------------------

func _vuelo(c: Rect2) -> void:
	var i: Dictionary = datos.get("ifcs", {})
	var vel := float(datos.get("velocidad", 0.0))
	var alt := float(datos.get("altura", 0.0))
	var cab := float(datos.get("cabeceo", 0.0))
	var alab := float(datos.get("alabeo", 0.0))
	var rumbo := float(datos.get("rumbo", 0.0))
	var pie := U(18.0)
	var zona := Rect2(c.position.x, c.position.y + U(9.0), c.size.x, c.size.y - pie - U(9.0))

	# --- Horizonte artificial, en una ventana central ---
	var hz := Rect2(zona.position.x + zona.size.x * 0.2, zona.position.y + U(1.0), zona.size.x * 0.6, zona.size.y - U(2.0))
	var centro := hz.get_center()
	var px_grado := hz.size.y / 50.0
	var a := deg_to_rad(alab)
	var arr := Vector2(sin(a), -cos(a))
	var dir := Vector2(-arr.y, arr.x)
	var h0 := centro - arr * (cab * px_grado)
	var ventana := PackedVector2Array([hz.position, Vector2(hz.end.x, hz.position.y), hz.end, Vector2(hz.position.x, hz.end.y)])
	draw_colored_polygon(ventana, CIELO)
	var lejos := hz.size.length() * 2.0
	var suelo := PackedVector2Array([h0 - dir * lejos, h0 + dir * lejos, h0 + dir * lejos - arr * lejos, h0 - dir * lejos - arr * lejos])
	for p in Geometry2D.intersect_polygons(ventana, suelo):
		draw_colored_polygon(p, TIERRA)
	for g in [-30, -20, -10, 10, 20, 30]:
		var cc: Vector2 = h0 + arr * (float(g) * px_grado)
		if not hz.grow(-U(2.0)).has_point(cc):
			continue
		var largo := hz.size.x * (0.10 if absi(g) % 20 == 10 else 0.16)
		_linea(cc - dir * largo, cc + dir * largo, Color(BLANCO, 0.8), 0.25)
		_t(cc + dir * (largo + U(1.0)) + Vector2(0, U(1.5)), str(absi(g)), 4.0, Color(BLANCO, 0.8))
	var ha := Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([h0 - dir * lejos, h0 + dir * lejos]), ventana)
	for seg in ha:
		if seg.size() >= 2:
			_linea(seg[0], seg[seg.size() - 1], BLANCO, 0.4)
	_marco(hz, CIAN_FLOJO, 0.3)
	# La mira fija de la nave.
	_linea(centro - Vector2(U(9), 0), centro - Vector2(U(3), 0), AMBAR, 0.7)
	_linea(centro + Vector2(U(3), 0), centro + Vector2(U(9), 0), AMBAR, 0.7)
	_linea(centro - Vector2(U(3), 0), centro + Vector2(0, U(2)), AMBAR, 0.7)
	_linea(centro + Vector2(U(3), 0), centro + Vector2(0, U(2)), AMBAR, 0.7)
	# --- El aire (IFCS, 20/10/2026): angulo de ataque, derrape, viento y PERDIDA ---
	if float(i.get("vAire", 0.0)) > 3.0:
		var perd := float(i.get("perdida", 0.0))
		var alfa := float(i.get("alfa", 0.0))
		var col_a := ROJO if perd > 0.3 else (AMBAR if absf(alfa) > 11.0 else BLANCO)
		_t(Vector2(hz.position.x + U(1.5), hz.end.y - U(1.5)), tr("α %+.1f°  β %+.1f°") % [alfa, float(i.get("beta", 0.0))], 3.8, col_a)
		var vw := Vector2(float(i.get("vientoLat", 0.0)), -float(i.get("vientoAde", 0.0)))
		if vw.length() > 0.5:
			var fc := Vector2(hz.end.x - U(4.0), hz.end.y - U(3.0))
			var dw := vw.normalized()
			_linea(fc - dw * U(2.2), fc + dw * U(2.2), BLANCO, 0.35)
			_linea(fc + dw * U(2.2), fc + dw * U(0.8) + dw.orthogonal() * U(1.2), BLANCO, 0.35)
			_linea(fc + dw * U(2.2), fc + dw * U(0.8) - dw.orthogonal() * U(1.2), BLANCO, 0.35)
			_t_der(fc.x - U(3.5), hz.end.y - U(1.5), tr("VIENTO %d") % int(round(vw.length())), 3.8, BLANCO)
		if perd > 0.3 and fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.3:
			_t_centro(centro.x, centro.y - U(6.0), "PÉRDIDA", 6.0, ROJO, true)

	# --- Cintas: velocidad a la izquierda, altura a la derecha ---
	var tope := float(i.get("tope", 0.0))
	_cinta(Rect2(zona.position.x + U(2.0), zona.position.y, zona.size.x * 0.2 - U(5.0), zona.size.y), vel, 10.0, "VEL m/s", false, tope)
	_cinta(Rect2(hz.end.x + U(3.0), zona.position.y, zona.size.x * 0.2 - U(5.0), zona.size.y), alt, 50.0, "ALT m", true, 0.0)

	# --- Rumbo, arriba ---
	var yr := c.position.y + U(6.5)
	var ancho_r := hz.size.x
	var px_g := ancho_r / 90.0
	_linea(Vector2(hz.position.x, yr), Vector2(hz.end.x, yr), CIAN_FLOJO, 0.25)
	var desde := int(floor((rumbo - 45.0) / 10.0)) * 10
	for k in 11:
		var g: int = desde + k * 10
		var dg: float = fmod(float(g) - rumbo + 540.0, 360.0) - 180.0
		var x: float = centro.x + dg * px_g
		if x < hz.position.x or x > hz.end.x:
			continue
		var gg: int = ((g % 360) + 360) % 360
		var et: String = {0: "N", 90: "E", 180: "S", 270: "O"}.get(gg, "")
		_linea(Vector2(x, yr), Vector2(x, yr - U(2.0 if et != "" else 1.0)), CIAN_FLOJO, 0.25)
		if et != "":
			_t_centro(x, yr - U(2.5), et, 4.2, CIAN)
		elif gg % 30 == 0:
			_t_centro(x, yr - U(2.5), str(gg / 10), 3.6, GRIS)
	var caja := Rect2(centro.x - U(6), yr + U(0.5), U(12), U(5.5))
	draw_rect(caja, FONDO, true)
	_marco(caja, AMBAR, 0.3)
	_t_centro(centro.x, caja.end.y - U(1.2), tr("%03d") % int(round(rumbo)), 4.5, AMBAR, true)

	# --- Pie: modos del IFCS y estado ---
	var y := c.end.y - pie + U(2.0)
	var x := U(2.0)
	var modo_ifcs := str(i.get("modo", "scm")).to_upper()
	if modo_ifcs == "PRECISION":
		modo_ifcs = "PRECISIÓN"
	x += _chip(Vector2(x, y), modo_ifcs, true, CIAN)
	x += _chip(Vector2(x, y), "DESACOPLADO" if bool(i.get("desacoplado", false)) else "ACOPLADO",
		true, AMBAR if bool(i.get("desacoplado", false)) else CIAN)
	x += _chip(Vector2(x, y), "G-SAFE", bool(i.get("gsafe", true)))
	x += _chip(Vector2(x, y), "CRUCERO", bool(i.get("crucero", false)))
	x += _chip(Vector2(x, y), "NIVELAR", bool(i.get("nivelar", false)))
	var asis := bool(i.get("asistido", false))
	x += _chip(Vector2(x, y), "ASISTIDO" if asis else "REALISTA", true, CIAN if asis else AMBAR)
	var g_txt := tr("%.1f G") % float(datos.get("g", 0.0))
	_t_der(c.end.x - U(2.0), y + U(5.0), g_txt, 5.0, AMBAR if float(datos.get("g", 0.0)) > 5.0 else BLANCO, true)
	var y2 := y + U(8.0)
	_t(Vector2(U(2.0), y2 + U(4.2)), _estado_posado(), 4.6, _color_posado())
	var boost := float(i.get("boost", 1.0))
	_t_der(c.end.x - U(24.0), y2 + U(4.2), "POSTC.", 3.8, GRIS)
	_barra(Rect2(c.end.x - U(22.0), y2 + U(1.3), U(20.0), U(3.0)), boost, CIAN if boost > 0.25 else AMBAR)
	# El deposito (server/combustible.js), a la izquierda de la postcombustion.
	var comb := float(datos.get("combustible", -1.0))
	if comb >= 0.0:
		var k := clampf(comb / maxf(1.0, float(datos.get("combustible_max", 100.0))), 0.0, 1.0)
		var rep := str(datos.get("repostando", ""))
		var col_c: Color = Color(0.45, 0.85, 1.0) if rep != "" else (Color(1.0, 0.35, 0.3) if k <= 0.2 else CIAN)
		_t_der(c.end.x - U(57.0), y2 + U(4.2), "▲ COMB." if rep != "" else "COMB.", 3.8, col_c if rep != "" else GRIS)
		_barra(Rect2(c.end.x - U(55.0), y2 + U(1.3), U(19.0), U(3.0)), k, col_c)


func _chip(pos: Vector2, s: String, encendido: bool, col: Color = CIAN) -> float:
	var t := 4.2
	var an := _ancho(s, t, encendido) + U(3.0)
	var r := Rect2(pos, Vector2(an, U(6.0)))
	if encendido:
		draw_rect(r, Color(col, 0.2), true)
	_marco(r, col if encendido else REJILLA, 0.25)
	_t(pos + Vector2(U(1.5), U(4.4)), s, t, col if encendido else CIAN_FLOJO, encendido)
	return an + U(1.2)


func _estado_posado() -> String:
	if bool(datos.get("subiendo", false)):
		return "SUBIENDO A LA PISTA"
	if bool(datos.get("posada", false)):
		return tr("POSADA · ") + str(datos.get("sitio", "")).to_upper()
	if bool(datos.get("posando", false)):
		return "POSADO AUTOMÁTICO EN CURSO"
	if bool(datos.get("puede_posar", false)):
		return "PUEDE POSAR · [L]"
	if bool(datos.get("perdida", false)):
		return "¡PÉRDIDA!"
	return str(datos.get("sitio", "")).to_upper()


func _color_posado() -> Color:
	if bool(datos.get("perdida", false)):
		return ROJO
	if bool(datos.get("posada", false)) or bool(datos.get("puede_posar", false)):
		return VERDE
	if bool(datos.get("posando", false)) or bool(datos.get("subiendo", false)):
		return AMBAR
	return GRIS


# Cinta vertical deslizante con la ventana del valor hacia el centro.
func _cinta(r: Rect2, valor: float, paso: float, rotulo: String, derecha: bool, tope: float) -> void:
	draw_rect(r, Color(FONDO_2, 0.8), true)
	_marco(r, REJILLA, 0.25)
	var centro := r.get_center().y
	var por_px := paso * 5.0 / r.size.y
	var v: float = floor((valor - r.size.y * 0.5 * por_px) / paso) * paso
	while v <= valor + r.size.y * 0.5 * por_px:
		var y: float = centro - (v - valor) / por_px
		if y > r.position.y + U(2) and y < r.end.y - U(2):
			var borde := r.position.x if derecha else r.end.x
			var s := 1.0 if derecha else -1.0
			_linea(Vector2(borde, y), Vector2(borde + s * U(2.0), y), CIAN_FLOJO, 0.25)
			if fmod(absf(v), paso * 2.0) < 0.001:
				var txt := str(int(v))
				if derecha:
					_t(Vector2(borde + U(3.0), y + U(1.5)), txt, 4.0, GRIS)
				else:
					_t_der(borde - U(3.0), y + U(1.5), txt, 4.0, GRIS)
		v += paso
	if tope > 0.0:
		var yt := centro - (tope - valor) / por_px
		if yt > r.position.y and yt < r.end.y:
			_linea(Vector2(r.position.x, yt), Vector2(r.end.x, yt), AMBAR, 0.5)
	var caja := Rect2(r.position.x - U(0.5), centro - U(4.0), r.size.x + U(1.0), U(8.0))
	draw_rect(caja, FONDO, true)
	_marco(caja, CIAN, 0.4)
	_t_centro(caja.get_center().x, centro + U(2.4), str(int(round(valor))), 6.5, BLANCO, true)
	_t_centro(r.get_center().x, r.position.y - U(1.0), rotulo, 3.8, GRIS)


# ------------------------------------------------------------
#  PILOTO · IFCS
# ------------------------------------------------------------

func _ifcs(c: Rect2) -> void:
	var i: Dictionary = datos.get("ifcs", {})
	var m := U(2.0)
	var col_an := (c.size.x - m * 5.0) / 4.0
	var fila_al := (c.size.y - m * 5.0) / 4.0
	var y := c.position.y + m
	var modo_ifcs := str(i.get("modo", "scm"))
	_t(Vector2(m, y + fila_al * 0.6), "MODO", 5.0, GRIS)
	var modos := [["precision", "PRECISIÓN"], ["scm", "SCM"], ["nav", "NAV"]]
	for k in 3:
		var r := Rect2(m + (col_an + m) * (k + 1), y, col_an, fila_al)
		_boton(r, "modo:" + str(modos[k][0]), str(modos[k][1]), true, modo_ifcs == str(modos[k][0]))
	y += fila_al + m
	var desac := bool(i.get("desacoplado", false))
	var fila2 := [
		["desacoplado", "DESACOPLADO" if desac else "ACOPLADO", desac, AMBAR if desac else CIAN],
		["gsafe", "G-SAFE", bool(i.get("gsafe", true)), CIAN],
		["crucero", "CRUCERO", bool(i.get("crucero", false)), CIAN],
		["nivelar", "NIVELAR", bool(i.get("nivelar", false)), CIAN],
		# La asistencia atmosferica: apagada es el vuelo realista (ambar, como DESACOPLADO).
		["asistido", "ASISTIDO" if bool(i.get("asistido", false)) else "REALISTA", true,
			CIAN if bool(i.get("asistido", false)) else AMBAR],
	]
	var col5 := (c.size.x - m * 6.0) / 5.0
	for k in 5:
		var f: Array = fila2[k]
		_boton(Rect2(m + (col5 + m) * k, y, col5, fila_al), "ifcs:" + str(f[0]), str(f[1]), true, bool(f[2]), f[3])
	y += fila_al + m
	var tope := float(i.get("tope", 0.0))
	var lim := float(i.get("limitador", 0.0))
	_t(Vector2(m, y + fila_al * 0.4), "LIMITADOR", 4.2, GRIS)
	_t(Vector2(m, y + fila_al * 0.85), (tr("%d m/s") % int(lim if lim > 0.0 else tope)) if tope > 0.0 else "—",
		6.0, AMBAR if lim > 0.0 else BLANCO, true)
	_boton(Rect2(m + (col_an + m), y, col_an, fila_al), "limitador:menos", "−", true, false, CIAN, 9.0)
	_boton(Rect2(m + (col_an + m) * 2.0, y, col_an, fila_al), "limitador:mas", "+", true, false, CIAN, 9.0)
	var motores := bool(datos.get("motores", true))
	var posada := bool(datos.get("posada", false))
	_boton(Rect2(m + (col_an + m) * 3.0, y, col_an, fila_al), "motores", "MOTORES ON" if motores else "MOTORES OFF",
		not motores or posada, motores, VERDE if motores else AMBAR)
	y += fila_al + m
	_boton_posar(Rect2(m, y, col_an * 2.0 + m, fila_al))
	_boton(Rect2(m + (col_an + m) * 2.0, y, col_an * 2.0 + m, fila_al), "parar", "DETENER",
		motores and not posada, false, AMBAR)


func _boton_posar(r: Rect2) -> void:
	var motores := bool(datos.get("motores", true))
	if bool(datos.get("posada", false)):
		# Solo con los motores al 100 %: encendidos no basta, tienen que haber calentado.
		_boton(r, "despegar", "DESPEGAR", bool(datos.get("motores_listos", motores)) and not bool(datos.get("subiendo", false)), false, VERDE)
	elif bool(datos.get("posando", false)):
		_boton(r, "abortar", "ABORTAR POSADO", true, true, AMBAR)
	else:
		_boton(r, "posar", "POSAR", bool(datos.get("puede_posar", false)), false, VERDE)


# ------------------------------------------------------------
#  NAV · RADAR
# ------------------------------------------------------------

func _radar(c: Rect2) -> void:
	var lado := c.size.x * 0.3
	var zona := Rect2(c.position, Vector2(c.size.x - lado, c.size.y))
	var centro := zona.get_center()
	var radio := minf(zona.size.x, zona.size.y) * 0.46
	var zoom: float = ZOOM_RADAR[_zoom]
	var rango := float(datos.get("rango", 9000.0)) * zoom
	for f in [0.25, 0.5, 0.75, 1.0]:
		draw_arc(centro, radio * f, 0.0, TAU, 64, REJILLA if f < 1.0 else CIAN_FLOJO, maxf(1.0, U(0.25)), true)
	_linea(centro - Vector2(radio, 0), centro + Vector2(radio, 0), REJILLA)
	_linea(centro - Vector2(0, radio), centro + Vector2(0, radio), REJILLA)
	# La nave, en el centro, mirando arriba.
	draw_colored_polygon(PackedVector2Array([centro + Vector2(0, -U(3)), centro + Vector2(U(2), U(2)),
		centro + Vector2(-U(2), U(2))]), AMBAR)
	var dentro := 0
	for k in datos.get("contactos", []):
		var p := Vector2(float(k.get("x", 0.0)), -float(k.get("y", 0.0))) / zoom
		var fuera := p.length() > 1.0
		if fuera:
			p = p.normalized()
		else:
			dentro += 1
		var pos := centro + p * radio
		var tipo := str(k.get("tipo", ""))
		var sel := bool(k.get("sel", false))
		var col := CIAN
		if tipo in ["ciudad", "evento", "puesto", "yacimiento"]:
			col = AMBAR
		elif tipo == "asteroid":
			col = GRIS
		if sel:
			col = ROJO
		var s := U(1.4)
		if fuera:
			_linea(pos - p * U(2.5), pos, col, 0.4)
			continue
		match tipo:
			"ciudad", "puesto":
				draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -s * 1.5), pos + Vector2(s * 1.5, 0),
					pos + Vector2(0, s * 1.5), pos + Vector2(-s * 1.5, 0)]), col)
			"evento":
				draw_arc(pos, s * 1.8, 0.0, TAU, 16, col, maxf(1.0, U(0.4)), true)
			"asteroid":
				draw_circle(pos, s * 0.7, col)
			"yacimiento":
				# Un aro que late, en ambar: lo unico del radar que no es un objeto.
				var late := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 6.0)
				draw_circle(pos, s * 0.8, AMBAR)
				draw_arc(pos, s * (1.6 + late * 1.4), 0.0, TAU, 20, Color(AMBAR, 1.0 - late * 0.7), maxf(1.0, U(0.4)), true)
			"station":
				_marco(Rect2(pos - Vector2(s, s) * 1.3, Vector2(s, s) * 2.6), col, 0.4)
			"caravana":
				# Una caravana de los caminos (CaravanasPlaneta.gd): un rectangulo ambar.
				draw_rect(Rect2(pos - Vector2(s, s * 0.7), Vector2(s * 2.0, s * 1.4)), AMBAR)
			"senal":
				# La señal de un hito (Senales.gd): un aro lento con su interrogacion.
				var lento := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 2.5)
				draw_arc(pos, s * (1.5 + lento), 0.0, TAU, 16, Color(0.8, 0.6, 1.0, 0.9 - lento * 0.4), maxf(1.0, U(0.35)), true)
				_t(pos + Vector2(s * 1.6, s), "?", 3.4, Color(0.8, 0.6, 1.0))
			_:
				draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -s * 1.5), pos + Vector2(s * 1.2, s),
					pos + Vector2(-s * 1.2, s)]), col)
		var alto := float(k.get("alto", 0.0))
		if absf(alto) > 150.0:
			_t(pos + Vector2(s * 1.8, s), "▲" if alto > 0.0 else "▼", 3.4, col)
		if sel:
			_marco(Rect2(pos - Vector2(s, s) * 2.6, Vector2(s, s) * 5.2), ROJO, 0.4)
	# Columna derecha: alcance, zoom y objetivo.
	var x := zona.end.x + U(1.0)
	var an := lado - U(3.0)
	var y := c.position.y + U(3.0)
	_t(Vector2(x, y + U(4)), "ALCANCE", 4.0, GRIS)
	_t(Vector2(x, y + U(11)), _km(rango), 7.0, BLANCO, true)
	y += U(14)
	_boton(Rect2(x, y, an * 0.5 - U(0.5), U(10)), "zoom+", "+", _zoom > 0, false, CIAN, 8.0)
	_boton(Rect2(x + an * 0.5 + U(0.5), y, an * 0.5 - U(0.5), U(10)), "zoom-", "−", _zoom < ZOOM_RADAR.size() - 1, false, CIAN, 8.0)
	y += U(14)
	_t(Vector2(x, y + U(4)), tr("%d CONTACTOS") % dentro, 4.0, GRIS)
	y += U(8)
	var obj := str(datos.get("objetivo", ""))
	_t(Vector2(x, y + U(4)), "OBJETIVO", 4.0, GRIS)
	_t(Vector2(x, y + U(10)), _cabe(obj if obj != "" else "—", 5.0, an), 5.0, ROJO if obj != "" else CIAN_FLOJO, true)
	if obj != "":
		_t(Vector2(x, y + U(16)), _km(float(datos.get("distancia", 0.0))), 5.0, BLANCO)
		_boton(Rect2(x, c.end.y - U(12), an, U(10)), "soltar", "SOLTAR", true, false, ROJO)


# ------------------------------------------------------------
#  NAV · SONAR (pesca)
# ------------------------------------------------------------

func _sonar(c: Rect2) -> void:
	var lado := c.size.x * 0.38
	var zona := Rect2(c.position, Vector2(c.size.x - lado, c.size.y))
	var centro := zona.get_center()
	var radio := minf(zona.size.x, zona.size.y) * 0.45
	var t := Time.get_ticks_msec() / 1000.0
	draw_circle(centro, radio, Color(0.0, 0.09, 0.07))
	for f in [0.33, 0.66, 1.0]:
		draw_arc(centro, radio * f, 0.0, TAU, 64, Color(VERDE, 0.22 if f < 1.0 else 0.5), maxf(1.0, U(0.25)), true)
	# El barrido: una aguja que gira dejando estela.
	var ang := fmod(t * 1.6, TAU)
	for i in 10:
		var a := ang - float(i) * 0.05
		_linea(centro, centro + Vector2(sin(a), -cos(a)) * radio, Color(VERDE, 0.32 * (1.0 - float(i) / 10.0)), 0.5)
	draw_colored_polygon(PackedVector2Array([centro + Vector2(0, -U(2.5)), centro + Vector2(U(1.7), U(1.7)),
		centro + Vector2(-U(1.7), U(1.7))]), AMBAR)
	var mejor: Dictionary = {}
	for b in datos.get("sonar", []):
		var p := Vector2(float(b.get("x", 0.0)), -float(b.get("y", 0.0))) / SONAR_RANGO
		if float(b.get("dist", 0.0)) < float(mejor.get("dist", INF)):
			mejor = b
		if p.length() > 1.0:
			# Fuera de alcance: una marca en el borde, con la distancia.
			var borde := centro + p.normalized() * radio
			_linea(borde - p.normalized() * U(3.0), borde, VERDE, 0.6)
			_t_centro(borde.x - p.normalized().x * U(6.0), borde.y - p.normalized().y * U(6.0) + U(1.5),
				_km(float(b.get("dist", 0.0))), 3.6, VERDE)
			continue
		var pos := centro + p * radio
		var r := maxf(U(1.2), float(b.get("radio", 120.0)) / SONAR_RANGO * radio)
		# Mas brillante justo despues de que pase la aguja.
		var ap := fmod(atan2(p.x, -p.y) + TAU, TAU)
		var desde := fmod(ang - ap + TAU, TAU)
		var brillo := 0.35 + 0.65 * clampf(1.0 - desde / 2.5, 0.0, 1.0)
		var lleno := clampf(float(b.get("restante", 0)) / maxf(1.0, float(b.get("cantidad", 1))), 0.0, 1.0)
		draw_circle(pos, r, Color(VERDE, (0.12 + 0.25 * lleno) * brillo))
		draw_arc(pos, r, 0.0, TAU, 28, Color(VERDE, brillo), maxf(1.0, U(0.35)), true)
		for k in 5:
			var q := pos + Vector2(sin(float(k) * 2.4 + t * 0.7), cos(float(k) * 1.7 + t * 0.5)) * r * 0.55
			draw_circle(q, U(0.45), Color(BLANCO, brillo * 0.8))
		_t_centro(pos.x, pos.y + r + U(4.0), str(b.get("especie", "")).split(" ")[0].to_upper(), 3.4, Color(VERDE, brillo))
	_t(Vector2(zona.position.x + U(2.0), c.end.y - U(2.0)), tr("ALCANCE ") + _km(SONAR_RANGO), 3.6, CIAN_FLOJO)

	# Columna derecha: el estado de la red y los dos numeros que mandan.
	var x := zona.end.x + U(1.0)
	var an := lado - U(3.0)
	var y := c.position.y + U(3.0)
	var estado := str(datos.get("pesca", ""))
	var titulo := "SIN RED"
	var detalle := "Instala la red de arrastre en un taller"
	var col := CIAN_FLOJO
	if bool(datos.get("red", false)):
		titulo = "RED RECOGIDA"
		detalle = "Fuera del mar"
		if SONAR_ESTADOS.has(estado):
			titulo = SONAR_ESTADOS[estado][0]
			detalle = SONAR_ESTADOS[estado][1]
			col = VERDE if estado in ["pescando", "pairo"] else (ROJO if estado in ["rapido", "llena"] else AMBAR)
			if estado == "rapido" and bool(datos.get("amarizada", false)):
				detalle = "Al pairo hay que estar parado"
	var late := 0.75 + 0.25 * sin(t * 5.0) if estado in ["pescando", "pairo"] else 1.0
	_t(Vector2(x, y + U(4)), "RED DE ARRASTRE", 4.0, GRIS)
	_t(Vector2(x, y + U(12)), _cabe(titulo, 7.5, an), 7.5, Color(col, late), true)
	_t(Vector2(x, y + U(18)), _cabe(detalle, 3.6, an), 3.6, BLANCO)
	y += U(24)
	var pairo := bool(datos.get("amarizada", false))
	var alt := float(datos.get("altura", 0.0))
	var vel := float(datos.get("velocidad", 0.0))
	if not pairo:
		_sonar_cinta(Rect2(x, y, an, U(5.0)), "ALTURA", alt, 60.0, 0.0, Ajustes.f("pesca_altura", SONAR_CABLE), tr("%d m") % int(alt))
		y += U(13)
		_sonar_cinta(Rect2(x, y, an, U(5.0)), "VELOCIDAD", vel, 60.0, SONAR_VEL[0], SONAR_VEL[1], tr("%d m/s") % int(vel))
	else:
		_sonar_cinta(Rect2(x, y, an, U(5.0)), "DERIVA", vel, 10.0, 0.0, Ajustes.f("pesca_pairo_vel", SONAR_PAIRO_VEL), tr("%d m/s") % int(vel))
	y += U(13)
	if not mejor.is_empty():
		_t(Vector2(x, y + U(4)), "BANCO MÁS CERCANO", 4.0, GRIS)
		_t(Vector2(x, y + U(10)), _cabe(str(mejor.get("especie", "")), 5.0, an), 5.0, VERDE, true)
		var d := float(mejor.get("dist", 0.0))
		var donde := "DEBAJO" if d < float(mejor.get("radio", 120.0)) else _km(d)
		_t(Vector2(x, y + U(15.5)), tr("%s · %d peces") % [donde, int(mejor.get("restante", 0))], 4.0, BLANCO)


# ------------------------------------------------------------
#  NAV · GAS (gigantes gaseosos, server/gas.js)
# ------------------------------------------------------------

func _gas(c: Rect2) -> void:
	var prof := float(datos.get("gas_prof", 0.0))
	var segura := float(datos.get("prof_segura", 450.0))
	var estado := str(datos.get("gas_estado", ""))
	var t := Time.get_ticks_msec() / 1000.0
	# A la izquierda, el profundimetro: de la capa de nubes al fondo.
	var col_w := c.size.x * 0.30
	var tubo := Rect2(c.position.x + col_w * 0.42, c.position.y + U(6.0), col_w * 0.22, c.size.y - U(12.0))
	draw_rect(tubo, FONDO_2, true)
	var y_de := func(m: float) -> float:
		return tubo.position.y + tubo.size.y * clampf(m / GAS_FONDO, 0.0, 1.0)
	# Franjas: sin gas, hidrogeno, helio. Y lo que aguanta el casco, en rojo debajo.
	draw_rect(Rect2(tubo.position.x, y_de.call(Ajustes.f("gas_prof_min", GAS_MIN)), tubo.size.x, y_de.call(Ajustes.f("gas_prof_helio", GAS_HELIO)) - y_de.call(Ajustes.f("gas_prof_min", GAS_MIN))),
		Color(CIAN, 0.18), true)
	draw_rect(Rect2(tubo.position.x, y_de.call(Ajustes.f("gas_prof_helio", GAS_HELIO)), tubo.size.x, tubo.end.y - y_de.call(Ajustes.f("gas_prof_helio", GAS_HELIO))),
		Color(AMBAR, 0.22), true)
	if segura < GAS_FONDO:
		var ys: float = y_de.call(segura)
		draw_rect(Rect2(tubo.position.x - U(1.0), ys, tubo.size.x + U(2.0), tubo.end.y - ys), Color(ROJO, 0.16), true)
		_linea(Vector2(tubo.position.x - U(2.5), ys), Vector2(tubo.end.x + U(2.5), ys), ROJO, 0.5)
		_t(Vector2(tubo.end.x + U(1.5), ys + U(1.2)), tr("LÍMITE ") + _km(segura), 3.2, ROJO)
	_marco(tubo, CIAN_FLOJO, 0.2)
	for m in [0.0, Ajustes.f("gas_prof_helio", GAS_HELIO), GAS_FONDO]:
		var ym: float = y_de.call(m)
		_linea(Vector2(tubo.position.x - U(1.2), ym), Vector2(tubo.position.x, ym), CIAN_FLOJO, 0.3)
		_t_der(tubo.position.x - U(1.6), ym + U(1.2), "NUBES" if m == 0.0 else ("FONDO" if m == GAS_FONDO else "HELIO"), 3.0, GRIS)
	# La aguja.
	var ya: float = y_de.call(prof)
	var peligro := prof > segura
	var col_aguja := ROJO if peligro else (VERDE if estado == "recogiendo" else BLANCO)
	draw_colored_polygon(PackedVector2Array([Vector2(tubo.end.x + U(0.4), ya), Vector2(tubo.end.x + U(3.0), ya - U(1.6)),
		Vector2(tubo.end.x + U(3.0), ya + U(1.6))]), col_aguja)
	draw_rect(Rect2(tubo.position.x, ya - U(0.35), tubo.size.x, U(0.7)), col_aguja, true)

	# A la derecha: profundidad, sifon, velocidad, presion y lo recogido.
	var x := c.position.x + col_w + U(2.0)
	var an := c.size.x - col_w - U(4.0)
	var y := c.position.y + U(3.0)
	_t(Vector2(x, y + U(4)), "PROFUNDIDAD", 4.0, GRIS)
	_t(Vector2(x, y + U(13)), tr("%d m") % int(prof) if prof > 0.0 else "SOBRE LAS NUBES", 8.0, col_aguja if prof > 0.0 else CIAN_FLOJO, true)
	y += U(17)
	var titulo := "SIFÓN CERRADO"
	var detalle := "Fuera de las nubes"
	var col := CIAN_FLOJO
	if GAS_ESTADOS.has(estado):
		titulo = GAS_ESTADOS[estado][0]
		detalle = GAS_ESTADOS[estado][1]
		col = VERDE if estado == "recogiendo" else (ROJO if estado in ["rapido", "llena"] else AMBAR)
	elif not bool(datos.get("sifon", false)):
		titulo = "SIN SIFÓN"
		detalle = "Se monta en las refinerías de gas"
	if estado == "recogiendo":
		detalle = ("Recogiendo HELIO-3" if prof >= Ajustes.f("gas_prof_helio", GAS_HELIO) else "Recogiendo HIDRÓGENO")
	var late := 0.75 + 0.25 * sin(t * 5.0) if estado == "recogiendo" else 1.0
	_t(Vector2(x, y + U(7)), _cabe(titulo, 6.5, an), 6.5, Color(col, late), true)
	_t(Vector2(x, y + U(12.5)), _cabe(detalle, 3.6, an), 3.6, BLANCO)
	y += U(18)
	var vel := float(datos.get("velocidad", 0.0))
	_sonar_cinta(Rect2(x, y, an, U(5.0)), "VELOCIDAD", vel, 120.0, 0.0, Ajustes.f("gas_vel_max", GAS_VEL), tr("%d m/s") % int(vel))
	y += U(12)
	# La presion: cuanto margen queda hasta el limite del casco.
	var margen := segura - prof
	var texto_p := tr("MARGEN ") + _km(margen) if margen >= 0.0 else tr("APLASTANDO · ") + _km(-margen) + tr(" DE MÁS")
	var col_p := VERDE if margen > 150.0 else (AMBAR if margen >= 0.0 else ROJO)
	if margen < 0.0:
		col_p = Color(ROJO, 0.6 + 0.4 * sin(t * 9.0))
	_t(Vector2(x, y + U(3)), "PRESIÓN", 3.6, GRIS)
	_t(Vector2(x, y + U(9)), _cabe(texto_p, 5.0, an), 5.0, col_p, true)
	y += U(13)
	var carga: Dictionary = datos.get("carga", {})
	_t(Vector2(x, y + U(3)), "EN BODEGA", 3.6, GRIS)
	_t(Vector2(x, y + U(9)), tr("H2 %d · He-3 %d") % [int(carga.get("Hidrógeno", 0)), int(carga.get("Helio-3", 0))], 5.0, BLANCO, true)


# Una cinta horizontal con la franja buena marcada en verde y la aguja.
func _sonar_cinta(r: Rect2, rotulo: String, v: float, tope: float, bien_desde: float, bien_hasta: float,
		texto: String) -> void:
	var bien := v >= bien_desde and v <= bien_hasta
	_t(Vector2(r.position.x, r.position.y - U(1.2)), rotulo, 3.6, GRIS)
	_t_der(r.end.x, r.position.y - U(1.2), texto, 4.2, VERDE if bien else AMBAR, true)
	draw_rect(r, FONDO_2, true)
	var a := r.position.x + r.size.x * clampf(bien_desde / tope, 0.0, 1.0)
	var b := r.position.x + r.size.x * clampf(bien_hasta / tope, 0.0, 1.0)
	draw_rect(Rect2(a, r.position.y, b - a, r.size.y), Color(VERDE, 0.3), true)
	_marco(r, CIAN_FLOJO, 0.2)
	var px := r.position.x + r.size.x * clampf(v / tope, 0.0, 1.0)
	draw_rect(Rect2(px - U(0.4), r.position.y - U(0.8), U(0.8), r.size.y + U(1.6)), VERDE if bien else AMBAR, true)


func _km(m: float) -> String:
	if m >= 10000.0:
		return tr("%d km") % int(round(m / 1000.0))
	if m >= 1000.0:
		return tr("%.1f km") % (m / 1000.0)
	return tr("%d m") % int(round(m))


# ------------------------------------------------------------
#  NAV · CONTACTOS
# ------------------------------------------------------------

func _contactos(c: Rect2) -> void:
	var lista: Array = datos.get("lista_contactos", [])
	var lado := c.size.x * 0.34
	var zona := Rect2(c.position + Vector2(U(1.5), U(1.5)), Vector2(c.size.x - lado - U(3.0), c.size.y - U(3.0)))
	if lista.is_empty():
		_t_centro(zona.get_center().x, zona.get_center().y, "SIN CONTACTOS EN ALCANCE", 5.0, CIAN_FLOJO)
	var sel := str(datos.get("objetivo_id", ""))
	_lista("contactos", zona, lista, U(10.0), func(r: Rect2, k: Dictionary, _i: int):
		var id := "sel:" + str(k.get("id", ""))
		var es_sel := str(k.get("id", "")) == sel
		var encima := senalado == id
		draw_rect(r, Color(ROJO, 0.25) if es_sel else (Color(CIAN, 0.18) if encima else FONDO_2), true)
		var col: Color = k.get("color", CIAN)
		_t(r.position + Vector2(U(1.5), r.size.y * 0.66), _cabe(str(k.get("nombre", "")), 4.8, r.size.x * 0.62), 4.8, col, es_sel)
		_t_der(r.end.x - U(1.5), r.position.y + r.size.y * 0.66, _km(float(k.get("dist", 0.0))), 4.6, BLANCO)
		botones.append({"id": id, "rect": r}))
	# Acciones sobre el objetivo fijado.
	var x := c.end.x - lado + U(1.0)
	var an := lado - U(2.5)
	var y := c.position.y + U(2.0)
	var obj := str(datos.get("objetivo", ""))
	_t(Vector2(x, y + U(4)), "OBJETIVO", 4.0, GRIS)
	_t(Vector2(x, y + U(10)), _cabe(obj if obj != "" else "Toca uno de la lista", 4.8, an), 4.8,
		ROJO if obj != "" else CIAN_FLOJO, obj != "")
	y += U(13)
	var tipo := str(datos.get("objetivo_tipo", ""))
	var hay := obj != ""
	var al := (c.end.y - y - U(2.0)) / 5.0 - U(1.0)
	var acciones := [["aproximar", "APROXIMAR"]]
	if tipo == "ship" or tipo == "npc":
		acciones.append(["formacion", "FORMACIÓN"])
	acciones.append(["warp", "CURVATURA"])
	if tipo == "asteroid" or (tipo == "planet" and bool(datos.get("posada", false))):
		acciones.append(["minar", "MINAR"])
	elif tipo == "stargate":
		acciones.append(["saltar", "SALTAR"])
	else:
		acciones.append(["laser", "LÁSER"])
	acciones.append(["soltar", "SOLTAR"])
	for a in acciones:
		_boton(Rect2(x, y, an, al), str(a[0]), str(a[1]), hay, false, ROJO if a[0] in ["soltar", "laser"] else CIAN)
		y += al + U(1.0)


# ------------------------------------------------------------
#  NAV · DESTINOS
# ------------------------------------------------------------

func _destinos(c: Rect2) -> void:
	var lista: Array = datos.get("destinos", [])
	var zona := Rect2(c.position + Vector2(U(1.5), U(1.5)), c.size - Vector2(U(3.0), U(3.0)))
	if lista.is_empty():
		_t_centro(zona.get_center().x, zona.get_center().y, "SIN DESTINOS CERCA", 5.0, CIAN_FLOJO)
		return
	var ruta := str(datos.get("ruta", ""))
	_lista("destinos", zona, lista, U(10.0), func(r: Rect2, d: Dictionary, _i: int):
		var id := "ruta:" + str(d.get("id", ""))
		var marcada := str(d.get("id", "")) == ruta
		var encima := senalado == id
		draw_rect(r, Color(VERDE, 0.22) if marcada else (Color(CIAN, 0.18) if encima else FONDO_2), true)
		var tipo := str(d.get("tipo", ""))
		var col := AMBAR if tipo == "evento" else (VERDE if marcada else (ROSA if tipo == "casa" else CIAN))
		# Flecha: hacia donde queda respecto al morro.
		var ang := deg_to_rad(float(d.get("rumbo_rel", 0.0)))
		var cf := r.position + Vector2(U(4.0), r.size.y * 0.5)
		var v := Vector2(sin(ang), -cos(ang))
		draw_colored_polygon(PackedVector2Array([cf + v * U(2.8), cf + v.rotated(2.5) * U(2.0),
			cf + v.rotated(-2.5) * U(2.0)]), col)
		_t(r.position + Vector2(U(8.5), r.size.y * 0.66), _cabe(str(d.get("nombre", "")), 4.8, r.size.x * 0.6), 4.8, col, marcada)
		_t_der(r.end.x - U(1.5), r.position.y + r.size.y * 0.66,
			("RUTA · " if marcada else "") + _km(float(d.get("dist", 0.0))), 4.6, BLANCO)
		botones.append({"id": id, "rect": r}))


# ------------------------------------------------------------
#  NAV · MAPA (MapaMovil.gd)
# ------------------------------------------------------------

func _mapa(c: Rect2) -> void:
	var mapa := get_tree().get_first_node_in_group("mapa_movil")
	var main := get_node_or_null("/root/Main")
	var red := _red()
	var nave: Node3D = null
	if main != null and red != null:
		nave = main.active_ships.get(red.local_player_id)
	var lado := c.size.x * 0.3
	var zona := Rect2(c.position, Vector2(c.size.x - lado, c.size.y))
	var centro := zona.get_center()
	var radio := minf(zona.size.x, zona.size.y) * 0.47
	if mapa == null or nave == null or not is_instance_valid(nave):
		_t_centro(centro.x, centro.y, "SIN MAPA", 5.0, CIAN_FLOJO)
		return
	var alc: float = mapa.alcance()
	var rumbo: float = mapa.rumbo(nave)
	var capas: Dictionary = mapa.capas(nave)
	var h := deg_to_rad(rumbo)
	# Pantalla (x derecha, y arriba, en metros) -> plano (este, norte).
	var a_plano := func(v: Vector2) -> Vector2:
		return Vector2(v.x * cos(h) + v.y * sin(h), -v.x * sin(h) + v.y * cos(h))
	var a_pantalla := func(q: Vector2) -> Vector2:
		var sx := q.x * cos(h) - q.y * sin(h)
		var sy := q.x * sin(h) + q.y * cos(h)
		return centro + Vector2(sx, -sy) / alc * radio
	# --- Relieve: un circulo con UV, recortado solo ---
	if mapa.textura != null:
		var ofs: Vector2 = capas["textura_ofs"]
		var a_tex: float = float(mapa.marco_textura.get("alcance", alc))
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for k in 48:
			var ang := TAU * float(k) / 48.0
			var v := Vector2(cos(ang), sin(ang))
			pts.append(centro + v * radio)
			var q: Vector2 = a_plano.call(Vector2(v.x, -v.y) * alc) - ofs
			uvs.append(Vector2(0.5 + q.x / (2.0 * a_tex), 0.5 - q.y / (2.0 * a_tex)))
		draw_polygon(pts, PackedColorArray([Color(1, 1, 1, 0.85)]), uvs, mapa.textura)
	for f in [0.5, 1.0]:
		draw_arc(centro, radio * f, 0.0, TAU, 64, REJILLA if f < 1.0 else CIAN_FLOJO, maxf(1.0, U(0.25)), true)
	# Norte: una N en el borde, donde quede.
	var pn: Vector2 = a_pantalla.call(Vector2(0, alc * 0.92))
	_t_centro(pn.x, pn.y + U(1.6), "N", 4.6, CIAN, true)
	# --- Bases del desierto: su zona de misiles en rojo ---
	for ba in capas.get("bases", []):
		var pb: Vector2 = a_pantalla.call(ba["p"])
		var rb: float = float(ba["radio"]) / alc * radio
		if pb.distance_to(centro) > radio + rb:
			continue
		var circ := PackedVector2Array()
		for k in 64:
			circ.append(pb + Vector2.from_angle(TAU * float(k) / 64.0) * rb)
		var borde := PackedVector2Array()
		for k in 64:
			borde.append(centro + Vector2.from_angle(TAU * float(k) / 64.0) * radio)
		# Recortada al circulo del mapa
		for trozo in Geometry2D.intersect_polygons(circ, borde):
			draw_colored_polygon(trozo, Color(ROJO, 0.16))
		for k in 64:
			var a0: Vector2 = circ[k]
			var a1: Vector2 = circ[(k + 1) % 64]
			if a0.distance_to(centro) <= radio and a1.distance_to(centro) <= radio:
				draw_line(a0, a1, Color(ROJO, 0.9), maxf(1.0, U(0.35)), true)
		if pb.distance_to(centro) <= radio:
			var sb := U(1.1)
			draw_rect(Rect2(pb - Vector2(sb, sb), Vector2(sb, sb) * 2.0), ROJO)
			_t_centro(pb.x, pb.y - sb - U(1.0), str(ba["nombre"]), 3.4, ROJO)
	# --- Ciudades ---
	for ci in capas["ciudades"]:
		var p: Vector2 = a_pantalla.call(ci["p"])
		if p.distance_to(centro) > radio:
			continue
		var rr: float = float(ci["radio"]) / alc * radio
		draw_arc(p, maxf(rr, U(1.2)), 0.0, TAU, 32, AMBAR, maxf(1.0, U(0.3)), true)
		_t_centro(p.x, p.y - maxf(rr, U(1.2)) - U(1.0), str(ci["nombre"]), 3.6, AMBAR)
	# --- Pueblos y puestos: punto lleno; los del mar, anillo ---
	for pu in capas.get("puestos", []):
		var pp: Vector2 = a_pantalla.call(pu["p"])
		if pp.distance_to(centro) > radio:
			continue
		var rp := maxf(float(pu["radio"]) / alc * radio, U(0.9))
		if bool(pu["mar"]):
			draw_arc(pp, rp, 0.0, TAU, 20, CIAN, maxf(1.0, U(0.35)), true)
		else:
			draw_circle(pp, rp, CIAN)
		_t_centro(pp.x, pp.y - rp - U(0.8), str(pu["nombre"]), 3.2, CIAN)
	# --- Pasillo ---
	var pas: Array = capas["pasillo"]
	if pas.size() == 2 and pas[0] != Vector2.INF and pas[1] != Vector2.INF:
		var a: Vector2 = a_pantalla.call(pas[0])
		var b: Vector2 = a_pantalla.call(pas[1])
		draw_dashed_line(a, b, VERDE, maxf(1.0, U(0.45)), U(1.5), true)
		draw_circle(b, U(0.9), VERDE)
	# --- Destino ---
	var dest: Dictionary = capas["destino"]
	if not dest.is_empty():
		var p: Vector2 = a_pantalla.call(dest["p"])
		var dentro := p.distance_to(centro) <= radio
		if not dentro:
			p = centro + (p - centro).normalized() * radio
		_linea(centro, p, Color(VERDE, 0.6), 0.3)
		var s := U(1.6)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), VERDE)
	# --- La nave, en el centro, mirando arriba ---
	draw_colored_polygon(PackedVector2Array([centro + Vector2(0, -U(3)), centro + Vector2(U(2), U(2)),
		centro + Vector2(-U(2), U(2))]), BLANCO)
	# --- Columna derecha ---
	var x := zona.end.x + U(1.0)
	var an := lado - U(3.0)
	var y := c.position.y + U(3.0)
	_t(Vector2(x, y + U(4)), "RUMBO", 4.0, GRIS)
	_t(Vector2(x, y + U(11)), tr("%03d°") % (roundi(rumbo) % 360), 7.0, BLANCO, true)
	y += U(14)
	_t(Vector2(x, y + U(4)), tr("ALCANCE ") + _km(alc), 4.0, GRIS)
	y += U(6)
	_boton(Rect2(x, y, an * 0.5 - U(0.5), U(9)), "mzoom+", "+", mapa.zoom > 0, false, CIAN, 8.0)
	_boton(Rect2(x + an * 0.5 + U(0.5), y, an * 0.5 - U(0.5), U(9)), "mzoom-", "−", mapa.zoom < mapa.ALCANCES.size() - 1, false, CIAN, 8.0)
	y += U(13)
	if not dest.is_empty():
		var dist := float(dest["dist"])
		var vel := float(datos.get("velocidad", 0.0))
		_t(Vector2(x, y + U(4)), "DESTINO", 4.0, GRIS)
		_t(Vector2(x, y + U(10)), _cabe(str(dest["nombre"]), 4.8, an), 4.8, VERDE, true)
		_t(Vector2(x, y + U(16)), _km(dist), 5.0, BLANCO)
		var eta := "—"
		if vel > 3.0:
			var seg := int(dist / vel)
			eta = tr("%d:%02d") % [seg / 60, seg % 60] if seg < 3600 else tr("%dh %02dm") % [seg / 3600, (seg / 60) % 60]
		_t(Vector2(x, y + U(22)), tr("ETA ") + eta, 4.6, CIAN)
		y += U(26)
	var torre := get_tree().get_first_node_in_group("torre")
	var e: Dictionary = torre.estado if torre else {}
	if bool(e.get("enZona", false)):
		var txt := "AUTORIZADO" if bool(e.get("autorizado", false)) else ("EN ESPERA" if bool(e.get("espera", false)) else "SIN PISTA")
		_t(Vector2(x, y + U(4)), "TORRE", 4.0, GRIS)
		_t(Vector2(x, y + U(10)), _cabe(str(e.get("ciudad", "")), 4.4, an), 4.4, CIAN)
		_t(Vector2(x, y + U(16)), txt, 4.6, VERDE if txt == "AUTORIZADO" else AMBAR, true)
		_boton(Rect2(x, c.end.y - U(12), an, U(10)), "torre", "LLAMAR TORRE", true, false, CIAN)


# ------------------------------------------------------------
#  SISTEMAS · ESTADO
# ------------------------------------------------------------

func _estado(c: Rect2) -> void:
	var m := U(2.5)
	var mitad := c.size.x * 0.5
	var y := c.position.y + m
	_t(Vector2(m, y + U(5)), _cabe(str(datos.get("nave", "")).to_upper(), 5.5, mitad - m), 5.5, CIAN, true)
	_t_der(c.end.x - m, y + U(5), tr("%s cr") % _miles(int(datos.get("creditos", 0))), 5.5, BLANCO, true)
	y += U(9)
	var al := (c.end.y - y - m) / 4.0
	# Los rotulos, algo hacia dentro: esta pantalla queda al borde de la
	# vista y la esquina de abajo se comia la C de COMBUSTIBLE.
	var sangria := m + U(3.0)
	for par in [["ESCUDO", "escudo", CIAN], ["BLINDAJE", "blindaje", CIAN], ["CASCO", "casco", CIAN]]:
		var f := float(datos.get(par[1], 0.0)) / 100.0
		var col: Color = par[2]
		if f < 0.3:
			col = ROJO
		_t(Vector2(sangria, y + al * 0.45), str(par[0]), 4.2, GRIS)
		_t_der(mitad - m, y + al * 0.45, tr("%d %%") % int(round(f * 100.0)), 4.2, BLANCO)
		_barra(Rect2(m, y + al * 0.55, mitad - m * 2.0, al * 0.28), f, col)
		y += al
	# El deposito (server/combustible.js) en lugar del condensador: el
	# condensador ya avisa solo cuando baja, el combustible no se veia.
	var comb := float(datos.get("combustible", -1.0))
	var cmax := maxf(1.0, float(datos.get("combustible_max", 100.0)))
	var fc := clampf(comb / cmax, 0.0, 1.0) if comb >= 0.0 else 0.0
	var rep := str(datos.get("repostando", "")) != ""
	var col_c: Color = Color(0.45, 0.85, 1.0) if rep else (ROJO if fc <= 0.2 else AMBAR)
	_t(Vector2(sangria, y + al * 0.45), "▲ COMBUSTIBLE" if rep else "COMBUSTIBLE", 4.2, col_c if rep else GRIS)
	_t_der(mitad - m, y + al * 0.45, (tr("%d / %d u") % [int(comb), int(cmax)]) if comb >= 0.0 else "--", 4.2, BLANCO)
	_barra(Rect2(m, y + al * 0.55, mitad - m * 2.0, al * 0.28), fc, col_c)
	var x := mitad + m
	var an := mitad - m * 2.0
	y = c.position.y + U(12)
	var bal := (c.end.y - y - m) / 4.0 - U(1.5)
	var armado := bool(datos.get("armado", false))
	_boton(Rect2(x, y, an, bal), "armas", "ARMAS ARMADAS" if armado else "ARMAS EN SEGURO [F5]",
		true, armado, ROJO if armado else VERDE)
	y += bal + U(1.5)
	var dispara := bool(datos.get("disparando", false))
	_boton(Rect2(x, y, an, bal), "laser", "LÁSER · DISPARANDO" if dispara else "LÁSER [F1]",
		str(datos.get("objetivo", "")) != "", dispara, ROJO)
	y += bal + U(1.5)
	var recarga := float(datos.get("escaner_recarga", 0.0))
	_boton(Rect2(x, y, an, bal), "escanear", (tr("ESCÁNER %ds") % int(ceil(recarga))) if recarga > 0.0 else "ESCANEAR [R]",
		recarga <= 0.0, bool(datos.get("escaneando", false)))
	y += bal + U(1.5)
	var motores := bool(datos.get("motores", true))
	_boton(Rect2(x, y, an, bal), "motores", "MOTORES ON" if motores else "MOTORES OFF",
		not motores or bool(datos.get("posada", false)), motores, VERDE if motores else AMBAR)


# ------------------------------------------------------------
#  SISTEMAS · CUADRO (fase 4 del punto 21 del ROADMAP)
#
#  El cuadro electrico de verdad (el CD-12 del habitaculo) manejado por la red
#  de datos: arriba, el balance de los dos buses; debajo, un disyuntor por
#  ramal con lo que alimenta, como esta y su prioridad. Abrir un ramal apaga
#  lo que cuelga de el y libera su consumo; la prioridad decide que se corta
#  primero cuando no hay potencia para todo (1 lo ultimo; lo vital, nunca).
# ------------------------------------------------------------

var _pedido_plano := false


func _abierto(linea_id: String) -> bool:
	var est: Dictionary = datos.get("sistemas", {})
	var c: Dictionary = est.get("cuadro", {}) if est.get("cuadro") is Dictionary else {}
	return (c.get("abiertos", []) as Array).has(linea_id)


func _cuadro(c: Rect2) -> void:
	var m := U(2.5)
	var plano: Dictionary = datos.get("sistemas_plano", {})
	var est: Dictionary = datos.get("sistemas", {})
	if plano.is_empty() or est.is_empty():
		_t_centro(c.get_center().x, c.get_center().y, "CONECTANDO CON EL CUADRO…", 5.0, GRIS)
		if not _pedido_plano and _red() != null:
			_pedido_plano = true
			_red().send_json({"type": "c_sistemas_pide", "plano": plano.is_empty()})
		return
	var y := c.position.y + m
	# --- Balance de los dos buses ---
	var bal: Dictionary = est.get("balance", {})
	var an := (c.size.x - m * 3.0) * 0.5
	var i := 0
	for par in [["BUS 800 V", "potencia"], ["RED 28 V", "auxiliar"]]:
		var b: Dictionary = bal.get(par[1], {})
		var gen := float(b.get("genera", 0.0))
		var dem := float(b.get("demanda", 0.0))
		var x := m + i * (an + m)
		var col := VERDE if dem <= gen + 0.001 and gen > 0.0 else (ROJO if gen <= 0.0 else AMBAR)
		_t(Vector2(x, y + U(4)), str(par[0]), 4.2, GRIS, true)
		_t_der(x + an, y + U(4), tr("%s / %s kW") % [_kw(dem), _kw(gen)], 4.2, col)
		_barra(Rect2(x, y + U(5.5), an, U(2.2)), clampf(dem / maxf(gen, 0.001), 0.0, 1.0) if gen > 0.0 else 1.0, col)
		i += 1
	y += U(10.5)
	_t(Vector2(m, y + U(3)), "DISYUNTOR", 3.4, CIAN_FLOJO)
	_t(Vector2(m + U(26), y + U(3)), "RAMAL", 3.4, CIAN_FLOJO)
	_t_der(c.end.x - m - U(9), y + U(3), "PRIORIDAD", 3.4, CIAN_FLOJO)
	y += U(4.5)
	var piezas_plano := {}
	for p in plano.get("piezas", []):
		piezas_plano[p["id"]] = p
	var tipos: Dictionary = plano.get("tipos", {})
	var ramales: Array = (plano.get("cuadro", {}) as Dictionary).get("ramales", [])
	var est_piezas: Dictionary = est.get("piezas", {})
	var lineas_rotas: Dictionary = est.get("lineas", {})
	var prios: Dictionary = (est.get("cuadro", {}) as Dictionary).get("prioridades", {}) if est.get("cuadro") is Dictionary else {}
	var pmin := int((plano.get("cuadro", {}) as Dictionary).get("prioridadMin", 1))
	var pmax := int((plano.get("cuadro", {}) as Dictionary).get("prioridadMax", 6))
	# Solo los ramales a piezas montadas (los de modulos sin comprar no salen).
	var filas := []
	for lid in ramales:
		var destino := str(lid).split("~")[1].split(".")[0]
		if est_piezas.has(destino):
			filas.append({"linea": str(lid), "pieza": destino})
	_lista("cuadro", Rect2(m, y, c.size.x - m * 2.0, c.end.y - y - m), filas, U(9.5), func(r: Rect2, f: Dictionary, _i: int):
		var lid: String = f["linea"]
		var pid: String = f["pieza"]
		var abierto := _abierto(lid)
		var roto := str(lineas_rotas.get(lid, ""))
		_boton(Rect2(r.position.x, r.position.y + U(0.6), U(23), r.size.y - U(1.2)), "dis:" + lid,
			"ABIERTO" if abierto else "CERRADO", true, not abierto, AMBAR if abierto else VERDE, 4.0)
		var pz: Dictionary = piezas_plano.get(pid, {})
		var e: Dictionary = est_piezas.get(pid, {})
		var red := "28 V" if lid.begins_with("cuadro.serv") else "800 V"
		var x := r.position.x + U(26)
		_t(Vector2(x, r.position.y + U(4.2)), _cabe(str(pz.get("nombre", pid)), 4.4, r.size.x * 0.48), 4.4, BLANCO)
		var estado := "EN SERVICIO"
		var col := VERDE
		if roto != "":
			estado = tr("LÍNEA ") + roto.to_upper()
			col = ROJO
		elif abierto:
			estado = "SIN TENSIÓN"
			col = AMBAR
		elif e.has("salud") and float(e["salud"]) <= 0.0:
			estado = "DESTROZADO"
			col = ROJO
		elif bool(e.get("recortada", false)):
			estado = "RECORTADO POR CARGA"
			col = AMBAR
		elif int(e.get("op", 0)) == 0:
			estado = "SIN SERVICIO"
			col = ROJO
		elif e.has("salud"):
			# Rindiendo entera (la que deja el taller al 80 %): gastada, no averiada.
			estado = ("GASTADO %d %%" if float(e.get("rend", 0.0)) >= 1.0 else "DAÑADO %d %%") % int(float(e["salud"]) * 100.0)
			col = AMBAR
		# Si lleva una pieza fabricada en el taller, quien la hizo y como esta.
		var montada: Dictionary = (est.get("montadas", {}) as Dictionary).get(pid, {}) if est.get("montadas") is Dictionary else {}
		var extra := ""
		if not montada.is_empty():
			extra = tr("   ★ %s · calidad %d · aguante %d %%") % [str(montada.get("fabricante", "taller")), int(float(montada.get("calidad", 0)) * 100.0),
				int(float(montada.get("aguante", 1)) * 100.0)]
		_t(Vector2(x, r.position.y + U(8.0)), _cabe(tr("%s · %s%s") % [red, estado, extra], 3.4, r.size.x * 0.55), 3.4, col)
		# Prioridad: la de su ficha, salvo que el piloto la haya cambiado.
		var ficha: Dictionary = tipos.get(str(pz.get("tipo", "")), {})
		var p0 := int(ficha.get("prioridad", 0))
		var xp := r.end.x - U(27)
		if p0 <= 0:
			_t_centro(xp + U(13.5), r.position.y + U(5.8), "VITAL", 4.0, CIAN_FLOJO, true)
		else:
			var pr := int(prios.get(pid, p0))
			_boton(Rect2(xp, r.position.y + U(0.6), U(8), r.size.y - U(1.2)), tr("pri:%s|%d") % [pid, pr - 1], "−", pr > pmin)
			_t_centro(xp + U(13.5), r.position.y + U(5.8), tr("P%d") % pr, 4.6, AMBAR if prios.has(pid) else BLANCO, true)
			_boton(Rect2(xp + U(19), r.position.y + U(0.6), U(8), r.size.y - U(1.2)), tr("pri:%s|%d") % [pid, pr + 1], "+", pr < pmax)
	)


func _kw(v: float) -> String:
	return (tr("%.1f") % v) if v < 10.0 else str(int(round(v)))


func _miles(n: int) -> String:
	var s := str(absi(n))
	var r := ""
	while s.length() > 3:
		r = "." + s.substr(s.length() - 3) + r
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + r


# ------------------------------------------------------------
#  SISTEMAS · CONTROLES (lo mismo que los interruptores fisicos)
# ------------------------------------------------------------

func _controles(c: Rect2) -> void:
	var m := U(2.5)
	var cols := 3
	var an := (c.size.x - m * (cols + 1)) / cols
	var rampa_cerrada := bool(datos.get("rampa_cerrada", false))
	var items := [
		["luces_cabina", "LUCES CABINA", bool(datos.get("luces_cabina", true)), true],
		["luces_trip", "LUCES TRIPULACIÓN", bool(datos.get("luces_trip", true)), true],
		["luces_bodega", "LUCES BODEGA", bool(datos.get("luces_bodega", true)), true],
		["puerta_cabina", "PUERTA ABIERTA" if bool(datos.get("puerta_cabina", false)) else "PUERTA CERRADA",
			bool(datos.get("puerta_cabina", false)), true],
		["rampa", "RAMPA CERRADA" if rampa_cerrada else "RAMPA ABIERTA", not rampa_cerrada,
			bool(datos.get("posada", false)) or not rampa_cerrada],
		["avionica", "APAGAR AVIÓNICA", false, true],
		["faro", "FARO ENCENDIDO" if bool(datos.get("faro", false)) else "FARO APAGADO",
			bool(datos.get("faro", false)), true],
		["vision", {"polarizado": "VISOR POLARIZADO", "nocturna": "VISOR NOCTURNO", "termica": "VISOR TÉRMICO"}.get(
			str(datos.get("vision", "normal")), "VISOR NORMAL"), str(datos.get("vision", "normal")) != "normal", true],
		["desempanar", "DESEMPAÑANDO…" if bool(datos.get("desempanando", false)) else "DESEMPAÑAR CRISTAL",
			bool(datos.get("desempanando", false)), true],
	]
	var filas := ceili(float(items.size()) / cols)
	var al := (c.size.y - m * (filas + 1.0)) / filas
	for k in items.size():
		var it: Array = items[k]
		var r := Rect2(m + (an + m) * (k % cols), c.position.y + m + (al + m) * (k / cols), an, al)
		var col := ROJO if it[0] == "avionica" else CIAN
		_boton(r, "ctl:" + str(it[0]), str(it[1]), bool(it[3]), bool(it[2]), col)


# ------------------------------------------------------------
#  AVISOS
# ------------------------------------------------------------

func _avisos(c: Rect2) -> void:
	var lista: Array = []
	if bool(datos.get("perdida", false)):
		lista.append(["PÉRDIDA DE SUSTENTACIÓN", ROJO])
	if float(datos.get("casco", 100.0)) < 30.0:
		lista.append(["CASCO CRÍTICO", ROJO])
	var calor_av := float(datos.get("calor", 0.0))
	if calor_av > 0.3:
		lista.append(["TEMPERATURA DEL CASCO", ROJO if calor_av > 0.65 else AMBAR])
	if float(datos.get("escudo", 100.0)) < 25.0:
		lista.append(["ESCUDO BAJO", AMBAR])
	if float(datos.get("capacitor", 100.0)) < 20.0:
		lista.append(["CONDENSADOR BAJO", AMBAR])
	var comb_av := float(datos.get("combustible", -1.0))
	if comb_av >= 0.0 and comb_av / maxf(1.0, float(datos.get("combustible_max", 100.0))) <= 0.2:
		lista.append(["COMBUSTIBLE BAJO", AMBAR])
	for quien in datos.get("te_fijan", []):
		lista.append([tr("TE FIJA: ") + str(quien).to_upper(), ROJO])
	if bool(datos.get("en_atmosfera", false)) and not bool(datos.get("posada", false)) \
			and not bool(datos.get("posando", false)) and float(datos.get("altura", 9999.0)) < 60.0:
		lista.append(["SUELO CERCA", AMBAR])
	if float(datos.get("usado", 0.0)) >= float(datos.get("capacidad", 1.0)) and float(datos.get("capacidad", 0.0)) > 0.0:
		lista.append(["BODEGA LLENA", AMBAR])
	if float(datos.get("peso_max", 0.0)) > 0.0 and float(datos.get("peso", 0.0)) > float(datos.get("peso_max", 0.0)) * 0.95:
		lista.append(["PESO AL LÍMITE", AMBAR])
	if not bool(datos.get("motores", true)):
		lista.append(["MOTORES APAGADOS", CIAN])
	if bool(datos.get("rampa_cerrada", false)) and bool(datos.get("posada", false)):
		lista.append(["RAMPA CERRADA", CIAN])
	if lista.is_empty():
		_t_centro(c.get_center().x, c.get_center().y + U(2), "SIN AVISOS", 7.0, VERDE, true)
		return
	var al := minf(U(13.0), (c.size.y - U(3.0)) / lista.size())
	var y := c.position.y + U(1.5)
	var parpadeo := fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.6
	for av in lista:
		var col: Color = av[1]
		var r := Rect2(U(1.5), y, c.size.x - U(3.0), al - U(1.0))
		draw_rect(r, Color(col, 0.22 if (col != ROJO or parpadeo) else 0.08), true)
		_marco(r, col, 0.3)
		_t(Vector2(r.position.x + U(2.0), r.get_center().y + U(2.0)), _cabe(str(av[0]), 5.4, r.size.x - U(4)), 5.4, col, true)
		y += al


func _registro(c: Rect2) -> void:
	var lista: Array = datos.get("registro", [])
	if lista.is_empty():
		_t_centro(c.get_center().x, c.get_center().y, "SIN MENSAJES", 5.0, CIAN_FLOJO)
		return
	var zona := Rect2(c.position + Vector2(U(1.5), U(1.5)), c.size - Vector2(U(3.0), U(3.0)))
	_lista("registro", zona, lista, U(15.0), func(r: Rect2, e: Dictionary, _i: int):
		draw_rect(r, FONDO_2, true)
		_t(r.position + Vector2(U(1.2), U(5.0)), str(e.get("hora", "")), 3.8, GRIS)
		var txt := str(e.get("texto", ""))
		_t(r.position + Vector2(U(1.2), U(11.5)), _cabe(txt, 4.6, r.size.x - U(2.4)), 4.6, e.get("color", BLANCO)))


# ------------------------------------------------------------
#  RADIO (Radio.gd: la emision del mundo)
# ------------------------------------------------------------

func _radio(c: Rect2) -> void:
	var radio := get_tree().get_first_node_in_group("radio")
	if radio == null:
		_t_centro(c.get_center().x, c.get_center().y, "SIN RADIO", 5.0, CIAN_FLOJO)
		return
	var m := U(2.0)
	var encendida: bool = radio.encendida
	var seg: Dictionary = radio.segmento()
	var y := c.position.y + m
	_t(Vector2(m, y + U(5.0)), _cabe(str(radio.emisora).to_upper(), 5.0, c.size.x - m * 2 - U(10.0)), 5.0, CIAN, true)
	_t_der(c.size.x - m, y + U(5.0), "ON" if encendida else "OFF", 5.0, VERDE if encendida else GRIS, true)
	y += U(9.0)
	var titulo := "—"
	var texto := ""
	var col := BLANCO
	match str(seg.get("tipo", "")):
		"musica":
			titulo = "♪ " + str(seg.get("titulo", ""))
		"voz":
			titulo = {"noticia": "ÚLTIMA HORA", "aviso": "COMUNICADO", "cierre": "NOTICIA",
				"recordatorio": "RECORDATORIO"}.get(str(seg.get("clase", "")), "LOCUTOR")
			texto = str(seg.get("texto", ""))
			col = AMBAR if str(seg.get("clase", "")) == "noticia" else BLANCO
		"cortinilla":
			titulo = "SINTONÍA"
		"silencio":
			titulo = "SIN MÚSICA"
	if not encendida:
		col = GRIS
	_t(Vector2(m, y + U(5.0)), _cabe(titulo, 5.2, c.size.x - m * 2), 5.2, col, true)
	y += U(8.0)
	if texto != "":
		# El texto del locutor, en lineas que quepan.
		var palabras := texto.split(" ")
		var linea := ""
		var lineas := 0
		for p in palabras:
			var prueba := (linea + " " + p).strip_edges()
			if _ancho(prueba, 3.8) > c.size.x - m * 2 and linea != "":
				_t(Vector2(m, y + U(4.0)), linea, 3.8, GRIS)
				y += U(5.0)
				lineas += 1
				linea = p
				if lineas >= 4:
					linea = "…"
					break
			else:
				linea = prueba
		_t(Vector2(m, y + U(4.0)), linea, 3.8, GRIS)
		y += U(6.0)
	var dur := float(seg.get("duracion", 0)) / 1000.0
	if dur > 0.0:
		_barra(Rect2(m, y, c.size.x - m * 2, U(2.0)), clampf(radio.posicion() / dur, 0.0, 1.0), CIAN)
	var abajo := c.position.y + c.size.y - m - U(14.0)
	var an := (c.size.x - m * 4) / 3.0
	_boton(Rect2(m, abajo, an, U(14.0)), "rad:alterna", "APAGAR" if encendida else "ENCENDER", true, encendida)
	_boton(Rect2(m * 2 + an, abajo, an, U(14.0)), "rad:vol-", "VOL −", encendida)
	_boton(Rect2(m * 3 + an * 2, abajo, an, U(14.0)), "rad:vol+", "VOL +", encendida)


# ------------------------------------------------------------
#  CARGA
# ------------------------------------------------------------

func _bodega(c: Rect2) -> void:
	var m := U(2.5)
	var mitad := c.size.x * 0.5
	var y := c.position.y + m
	var usado := float(datos.get("usado", 0.0))
	var cap := maxf(float(datos.get("capacidad", 1.0)), 1.0)
	_t(Vector2(m, y + U(5)), "VOLUMEN", 4.2, GRIS)
	_t_der(mitad - m, y + U(5), tr("%d / %d m³") % [int(usado), int(cap)], 4.6, BLANCO, true)
	_barra(Rect2(m, y + U(7), mitad - m * 2.0, U(4)), usado / cap, CIAN if usado < cap else AMBAR)
	y += U(15)
	var kg := float(datos.get("peso", 0.0))
	var kg_max := float(datos.get("peso_max", 0.0))
	_t(Vector2(m, y + U(5)), "PESO", 4.2, GRIS)
	_t_der(mitad - m, y + U(5), (tr("%d / %d kg") % [int(kg), int(kg_max)]) if kg_max > 0.0 else tr("%d kg") % int(kg), 4.6, BLANCO, true)
	_barra(Rect2(m, y + U(7), mitad - m * 2.0, U(4)), kg / maxf(kg_max, 1.0), CIAN if kg < kg_max * 0.95 else AMBAR)
	y += U(15)
	_t(Vector2(m, y + U(5)), "CAJAS A BORDO", 4.2, GRIS)
	_t_der(mitad - m, y + U(5), str((datos.get("cajas", []) as Array).size()), 4.6, BLANCO, true)
	y += U(11)
	_refineria(Rect2(m, y, mitad - m * 2.0, c.end.y - y - m))
	var x := mitad + m
	y = c.position.y + m
	_t(Vector2(x, y + U(5)), "MINERAL", 4.2, GRIS)
	y += U(8)
	var bodega: Dictionary = datos.get("bodega", {})
	# Los del mar solo si se llevan: no caben siete filas fijas.
	for par in [["Feldespato", AMBAR], ["Corindón", CIAN], ["Piroxeno", Color(0.75, 0.5, 1.0)], ["Agua Pesada", Color(0.4, 0.7, 1.0)],
			["Salmuera", Color(1.0, 0.72, 0.86)], ["Cristal Abisal", Color(0.3, 1.0, 0.72)], ["Clatrato de Gas", Color(1.0, 0.52, 0.28)],
			["Sardina Estelar", Color(0.78, 0.84, 0.9)], ["Atún de Plata", Color(0.62, 0.68, 0.78)],
			["Bacalao Polar", Color(0.75, 0.7, 0.55)], ["Calamar Abisal", Color(0.9, 0.45, 0.6)]]:
		var v := float(bodega.get(par[0], 0.0))
		if v <= 0.0 and not (par[0] in ["Feldespato", "Corindón", "Piroxeno", "Agua Pesada"]):
			continue
		_t(Vector2(x, y + U(5)), str(par[0]), 4.6, par[1])
		_t_der(c.end.x - m, y + U(5), tr("%d u") % int(v), 4.6, BLANCO)
		y += U(8.5)


# NetworkManager, si esta (los bancos de --script no cargan los autoloads).
func _red() -> Node:
	return get_node_or_null("/root/NetworkManager") if is_inside_tree() else null


# La refineria de a bordo: en que fase va, cuanto le falta y sus dos mandos.
func _refineria(r: Rect2) -> void:
	if r.size.y < U(20):
		return
	var red := _red()
	var st: Dictionary = red.call("refineria_estado") if red != null else {}
	if st.is_empty() or not st.has("total"):
		st["total"] = 12.0
	var cola := int(st.get("cola", 0))
	var total := maxf(0.1, float(st.get("total", 12.0)))
	var prog := clampf(1.0 - float(st.get("restante", 0.0)) / total, 0.0, 1.0)
	var y := r.position.y
	draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), REJILLA, maxf(1.0, 0.2 * _u))
	y += U(1.5)
	var texto := "PARADA"
	var col := CIAN_FLOJO
	var barra := -1.0
	var barra_col := CIAN
	if bool(st.get("recalentada", false)):
		texto = "RECALENTADA · PURGAR"
		col = ROJO if fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.5 else AMBAR
	elif float(st.get("purgaS", 0.0)) > 0.0:
		texto = tr("PURGANDO · %d s") % int(ceil(float(st.get("purgaS", 0.0))))
		col = BLANCO
	elif bool(st.get("esperando", false)):
		var calor := float(st.get("esperaS", 0.0)) / maxf(1.0, float(st.get("recalentarS", 60.0)))
		texto = tr("BANDEJA LLENA · %d EN COLA") % cola
		col = AMBAR
		barra = clampf(calor, 0.0, 1.0)
		barra_col = ROJO if calor > 0.6 else AMBAR
	elif cola > 0:
		var fase := "TRITURANDO" if prog < 0.45 else ("FUNDIENDO" if prog < 0.9 else "COLANDO")
		texto = tr("%s · %d EN COLA · %d s") % [fase, cola, int(ceil(float(st.get("restante", 0.0))))]
		col = VERDE
		barra = prog
	elif float(st.get("caliente", 0.0)) > 0.0:
		texto = tr("CAJA AL ROJO · %d s") % int(ceil(float(st.get("caliente", 0.0))))
		col = AMBAR
	elif bool(st.get("bandeja", false)):
		texto = "CAJA LISTA EN LA BANDEJA"
		col = VERDE
	_t(Vector2(r.position.x, y + U(4.5)), "REFINERÍA", 4.2, GRIS)
	y += U(6.5)
	_t(Vector2(r.position.x, y + U(4.5)), _cabe(texto, 4.4, r.size.x), 4.4, col, true)
	y += U(6.5)
	if barra >= 0.0:
		_barra(Rect2(r.position.x, y, r.size.x, U(3)), barra, barra_col)
	y += U(5)
	var alto := minf(U(11), r.end.y - y)
	if alto < U(7):
		return
	var an := (r.size.x - U(2)) * 0.5
	var bodega: Dictionary = datos.get("bodega", {})
	var hay_mineral := false
	for v in bodega.values():
		if float(v) >= 5.0:
			hay_mineral = true
	var recalentada := bool(st.get("recalentada", false))
	_boton(Rect2(r.position.x, y, an, alto), "ref:refinar", "REFINAR", hay_mineral and not recalentada, false, VERDE)
	_boton(Rect2(r.position.x + an + U(2), y, an, alto), "ref:purgar", "PURGAR", recalentada, recalentada, ROJO)


func _cajas(c: Rect2) -> void:
	var lista: Array = datos.get("cajas", [])
	var zona := Rect2(c.position + Vector2(U(1.5), U(1.5)), c.size - Vector2(U(3.0), U(3.0)))
	if lista.is_empty():
		_t_centro(zona.get_center().x, zona.get_center().y, "BODEGA VACÍA", 5.0, CIAN_FLOJO)
		return
	_lista("cajas", zona, lista, U(10.0), func(r: Rect2, k: Dictionary, _i: int):
		draw_rect(r, FONDO_2, true)
		var nombre := tr("%s · %s") % [str(k.get("producto", "")).capitalize(), str(k.get("talla", ""))]
		_t(r.position + Vector2(U(1.5), r.size.y * 0.66), _cabe(nombre, 4.6, r.size.x * 0.5), 4.6, CIAN)
		_t(r.position + Vector2(r.size.x * 0.52, r.size.y * 0.66), _cabe(str(k.get("contratoId", "")), 4.0, r.size.x * 0.25), 4.0, GRIS)
		_t_der(r.end.x - U(1.5), r.position.y + r.size.y * 0.66, tr("%d kg%s") % [int(k.get("kg", 0)),
			" · AMARRADA" if bool(k.get("amarrada", false)) else ""], 4.4, BLANCO))


# La camara ventral (CamaraAterrizaje): lo que hay justo debajo, con la
# reticula en el centro, la deriva lateral (flecha) y donde tocara tierra
# si sigue asi (aspa: verde dentro de la reticula). Arriba en la imagen, el
# morro; a la derecha, la derecha del piloto.
func _camara(c: Rect2) -> void:
	var ca := get_tree().get_first_node_in_group("camara_aterrizaje")
	var zona := Rect2(c.position + Vector2(U(1.0), U(1.0)), c.size - Vector2(U(2.0), U(2.0)))
	if ca == null:
		_t_centro(zona.get_center().x, zona.get_center().y, "SIN CÁMARA VENTRAL", 5.5, CIAN_FLOJO)
		return
	var alt := float(datos.get("altura", 0.0))
	ca.pide(zona.size, alt)
	var tex: Texture2D = ca.textura()
	if tex != null:
		draw_texture_rect(tex, zona, false)
	_marco(zona, REJILLA)
	var posada := bool(datos.get("posada", false))
	var o := zona.get_center()
	var v: Vector3 = ca.vel_local
	# En la imagen: derecha = +x del casco, arriba = -z (el morro); en
	# pixeles la y crece hacia abajo.
	var deriva := Vector2(v.x, v.z)
	var toma: Vector2 = ca.punto_de_toma(alt)
	var p_toma := zona.position + toma * zona.size
	var hay_toma := toma.x >= 0.0 and zona.has_point(p_toma)
	var radio := U(7.0)
	var centrada := not posada and deriva.length() < 0.35 and (not hay_toma or p_toma.distance_to(o) < radio)
	var col := VERDE if centrada else CIAN
	# La reticula: circulo con cruz abierta y marcas de escala.
	draw_arc(o, radio, 0.0, TAU, 40, col, maxf(1.0, U(0.35)), true)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_linea(o + d * radio * 0.35, o + d * radio * 0.8, col, 0.3)
		_linea(o + d * radio * 1.25, o + d * radio * 2.2, Color(col, 0.6), 0.25)
	draw_circle(o, U(0.45), col)
	# La deriva: 1 m/s = 4 U, sin salirse de la imagen.
	if not posada and deriva.length() > 0.08:
		var largo := minf(deriva.length() * U(4.0), minf(zona.size.x, zona.size.y) * 0.45)
		var dir := deriva.normalized()
		var fin := o + dir * largo
		var col_d := AMBAR if deriva.length() > 1.5 else BLANCO
		_linea(o, fin, col_d, 0.45)
		var lado := dir.orthogonal() * U(1.2)
		draw_colored_polygon(PackedVector2Array([fin + dir * U(1.8), fin + lado, fin - lado]), col_d)
	# Donde tocara tierra.
	if hay_toma:
		var col_t := VERDE if p_toma.distance_to(o) < radio else AMBAR
		var k := U(1.6)
		_linea(p_toma - Vector2(k, k), p_toma + Vector2(k, k), col_t, 0.45)
		_linea(p_toma - Vector2(k, -k), p_toma + Vector2(k, -k), col_t, 0.45)
	# Los numeros, sobre una franja oscura para que se lean con sol.
	var arriba := Rect2(zona.position, Vector2(zona.size.x, U(8.0)))
	draw_rect(arriba, Color(FONDO, 0.7), true)
	_t(arriba.position + Vector2(U(1.5), U(5.6)), "CÁMARA VENTRAL", 4.0, CIAN, true)
	_t_der(arriba.end.x - U(1.5), arriba.position.y + U(5.6), tr("ALT %d m   %s %.1f m/s") % [
		int(alt), tr("BAJA") if v.y < 0.0 else tr("SUBE"), absf(v.y)], 4.2, BLANCO, true)
	var abajo := Rect2(zona.position.x, zona.end.y - U(8.0), zona.size.x, U(8.0))
	draw_rect(abajo, Color(FONDO, 0.7), true)
	var tren := bool(datos.get("tren", false))
	var col_tren := VERDE if tren else (ROJO if alt < CAMARA_AUTO_ALTURA and not posada else GRIS)
	_t(abajo.position + Vector2(U(1.5), U(5.6)), "TREN FUERA" if tren else "TREN DENTRO", 4.0, col_tren, true)
	if ca.foco_encendido():
		_t(abajo.position + Vector2(U(1.5) + maxf(_ancho("TREN DENTRO", 4.0, true), _ancho("TREN FUERA", 4.0, true)) + U(4.0), U(5.6)), "FOCO", 4.0, AMBAR, true)
	var estado := "EN TIERRA" if posada else ("CENTRADA" if centrada else tr("DERIVA %.1f m/s") % deriva.length())
	_t_der(abajo.end.x - U(1.5), abajo.position.y + U(5.6), estado,
		4.0, VERDE if (posada or centrada) else (AMBAR if deriva.length() > 1.5 else BLANCO), true)


# La camara del pasaje (ViajerosCabina): la imagen, y sobre cada viajero su
# nombre y su confort. Solo se dibuja mientras esta pagina se ve.
func _pasaje(c: Rect2) -> void:
	var vc := get_tree().get_first_node_in_group("viajeros_cabina")
	var zona := Rect2(c.position + Vector2(U(1.0), U(1.0)), c.size - Vector2(U(2.0), U(2.0)))
	if vc == null or vc.cuerpos().is_empty():
		_t_centro(zona.get_center().x, zona.get_center().y - U(3), "PASAJE VACÍO", 5.5, CIAN_FLOJO)
		_t_centro(zona.get_center().x, zona.get_center().y + U(5), "Los viajeros embarcan en el pueblo de origen", 4.0, GRIS)
		return
	vc.pide_camara(zona.size)
	var tex: Texture2D = vc.textura_camara()
	if tex != null:
		draw_texture_rect(tex, zona, false)
	_marco(zona, REJILLA)
	for e in vc.etiquetas_camara():
		var p: Vector2 = zona.position + (e["p"] as Vector2) * zona.size
		if not zona.has_point(p):
			continue
		var conf := float(e["confort"])
		var col := VERDE if conf >= 70.0 else (AMBAR if conf >= 40.0 else ROJO)
		var nom := str(e["nombre"]).get_slice(" ", 0)
		var an := maxf(_ancho(nom, 3.6, true), U(9.0))
		var r := Rect2(p - Vector2(an * 0.5 + U(0.8), U(7.0)), Vector2(an + U(1.6), U(6.2)))
		draw_rect(r, Color(FONDO, 0.75), true)
		_t_centro(p.x, r.position.y + U(3.4), nom, 3.6, BLANCO, true)
		_barra(Rect2(r.position.x + U(0.8), r.position.y + U(4.3), r.size.x - U(1.6), U(1.1)), conf / 100.0, col)
	_t(zona.position + Vector2(U(1.5), U(5.0)), tr("CÁMARA DEL PASAJE · %d A BORDO") % vc.cuerpos().size(), 3.8, CIAN, true)
	# Lo que pasa en ruta (ViajerosHUD.alerta_pasaje): urgencia, ventanilla, rachas por delante
	var hud := get_tree().get_first_node_in_group("viajeros_hud")
	if hud != null and hud.has_method("alerta_pasaje"):
		var al: Array = hud.alerta_pasaje()
		if str(al[0]) != "":
			var franja := Rect2(zona.position.x, zona.end.y - U(8.0), zona.size.x, U(8.0))
			draw_rect(franja, Color(FONDO, 0.8), true)
			_t_centro(franja.get_center().x, franja.position.y + U(5.2), str(al[0]).substr(2), 3.8, ROJO if al[1] == UIStyle.COL_RED else AMBAR, true)


func _contratos(c: Rect2) -> void:
	var lista: Array = datos.get("contratos", [])
	var zona := Rect2(c.position + Vector2(U(1.5), U(1.5)), c.size - Vector2(U(3.0), U(3.0)))
	if lista.is_empty():
		_t_centro(zona.get_center().x, zona.get_center().y - U(3), "SIN CONTRATOS", 5.5, CIAN_FLOJO)
		_t_centro(zona.get_center().x, zona.get_center().y + U(5), "El tablón está en cada puesto de carga", 4.0, GRIS)
		return
	var ruta := str(datos.get("ruta", ""))
	_lista("contratos", zona, lista, U(20.0), func(r: Rect2, k: Dictionary, _i: int):
		var id := str(k.get("ruta", ""))
		var activa := id != "" and ruta == id
		draw_rect(r, Color(CIAN, 0.10) if activa else FONDO_2, true)
		var col: Color = k.get("color", BLANCO)
		var txt := str(k.get("texto", ""))
		var partes := txt.split("   ")
		# Con puesto: a la derecha, hacia donde queda y el boton de RUMBO (como en EVENTOS).
		var an_btn := U(17.0) if id != "" else 0.0
		var an_txt := r.size.x - an_btn - U(4.0)
		var linea2 := partes[1] if partes.size() > 1 else ""
		if k.has("rumbo_rel"):
			var rumbo := float(k["rumbo_rel"])
			var lado := "▲ de frente" if absf(rumbo) < 15.0 else (tr("▶ %d°") % int(round(rumbo)) if rumbo > 0.0 else tr("◀ %d°") % int(round(-rumbo)))
			linea2 = lado + ("  ·  " + linea2 if linea2 != "" else "")
		_t(r.position + Vector2(U(1.5), U(7.0)), _cabe(partes[0], 4.6, an_txt), 4.6, col, activa)
		if linea2 != "":
			_t(r.position + Vector2(U(1.5), U(15.0)), _cabe(linea2, 4.2, an_txt), 4.2, VERDE if activa else GRIS)
		if id != "":
			var rb := Rect2(r.end.x - an_btn - U(1.0), r.position.y + U(2.5), an_btn, r.size.y - U(5.0))
			_boton(rb, "ruta:" + id, "QUITAR" if activa else "RUMBO", k.has("rumbo_rel") or activa, activa, VERDE, 4.2))


# ------------------------------------------------------------
#  CONTRATOS · EVENTOS
# ------------------------------------------------------------

# Los eventos abiertos del sistema, del mas cercano al mas lejano. Cada
# fila: que es, donde (ciudad Y planeta: hay una Refineria Gamma en cada
# uno), como va, a cuanto queda y hacia donde, y un boton para poner rumbo.
func _eventos(c: Rect2) -> void:
	var lista: Array = datos.get("eventos", [])
	var zona := Rect2(c.position + Vector2(U(1.5), U(1.5)), c.size - Vector2(U(3.0), U(3.0)))
	if lista.is_empty():
		_t_centro(zona.get_center().x, zona.get_center().y - U(3), "SIN EVENTOS ACTIVOS", 5.5, CIAN_FLOJO)
		_t_centro(zona.get_center().x, zona.get_center().y + U(5), "Las noticias del sistema aparecen aquí", 4.0, GRIS)
		return
	var ruta := str(datos.get("ruta", ""))
	_lista("eventos", zona, lista, U(20.0), func(r: Rect2, k: Dictionary, _i: int):
		var e: Dictionary = k.get("evento", {})
		var id := str(k.get("id", ""))
		var activa := ruta == id
		draw_rect(r, Color(CIAN, 0.10) if activa else FONDO_2, true)
		var col := _color_evento(str(e.get("tipo", "")))
		var an_btn := U(17.0)
		var an_txt := r.size.x - an_btn - U(4.0)
		var otro := str(k.get("otro_sistema", ""))
		var cab := str(k.get("nombre", "Evento"))
		if otro != "":
			cab += tr(" · SISTEMA ") + otro.to_upper()
		else:
			var d := float(k.get("dist", 0.0))
			var dist := tr("%.1f km") % (d / 1000.0) if d >= 1000.0 else tr("%d m") % int(d)
			var rumbo := float(k.get("rumbo_rel", 0.0))
			var lado := "▲" if absf(rumbo) < 15.0 else (tr("▶ %d°") % int(round(rumbo)) if rumbo > 0.0 else tr("◀ %d°") % int(round(-rumbo)))
			cab += tr(" · %s %s") % [dist, lado]
		_t(r.position + Vector2(U(1.5), U(7.0)), _cabe(cab, 4.6, an_txt), 4.6, col, true)
		var lugar := str(e.get("ciudad", ""))
		if str(e.get("planeta", "")) != "":
			lugar += " (" + str(e.get("planeta", "")) + ")"
		var linea2 := lugar
		var est := _estado_evento(e)
		if est != "":
			linea2 += " · " + est
		_t(r.position + Vector2(U(1.5), U(15.0)), _cabe(linea2, 4.2, an_txt), 4.2, GRIS)
		var rb := Rect2(r.end.x - an_btn - U(1.0), r.position.y + U(2.5), an_btn, r.size.y - U(5.0))
		if otro != "":
			# A otro sistema no se pone rumbo: se salta (mapa F4).
			_marco(rb, REJILLA)
			_t_centro(rb.get_center().x, rb.get_center().y + U(1.5), "SALTO", 4.2, CIAN_FLOJO)
		else:
			_boton(rb, "ruta:" + id, "QUITAR" if activa else "RUMBO", true, activa, col, 4.2))


func _color_evento(tipo: String) -> Color:
	match tipo:
		"batalla", "patrulla": return ROJO
		"escasez": return AMBAR
		"convoy", "descubrimiento": return VERDE
		"derelicto": return Color(0.75, 0.65, 1.0)
		"socorro": return ROSA
	return CIAN


# Como va el evento y cuanto le queda.
func _estado_evento(e: Dictionary) -> String:
	var tipo := str(e.get("tipo", ""))
	var resto := float(e.get("resto", 1.0))
	var partes := PackedStringArray()
	match tipo:
		"batalla":
			partes.append(tr("%d - %d") % [int(e.get("fuerzaA", 0)), int(e.get("fuerzaB", 0))])
		"escasez":
			partes.append(tr("falta %d%%") % maxi(1, int(round(resto * 100.0))))
		"descubrimiento", "socorro":
			partes.append(tr("queda %d%%") % maxi(0, int(round(resto * 100.0))))
	var hasta := float(e.get("hasta", 0.0))
	if hasta > 0.0:
		var seg := int((hasta - Time.get_unix_time_from_system() * 1000.0) / 1000.0)
		if seg > 0:
			partes.append((tr("%d min") % ceili(seg / 60.0)) if seg < 3600 else (tr("%dh %02dm") % [seg / 3600, (seg / 60) % 60]))
	return " · ".join(partes)

