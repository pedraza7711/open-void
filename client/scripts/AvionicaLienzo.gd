extends Control

# ============================================================
#  LIENZO DE UN INSTRUMENTO
#
#  Lo que se dibuja DENTRO de una pantalla de la cabina. Va en un
#  SubViewport pequeño -256 de ancho- y se magnifica sobre el cristal,
#  asi que los pixeles se ven: es el aspecto de fosforo verde de la
#  referencia, y sale del tamaño del lienzo, no de un shader.
#
#  NADA DE ADORNO. Cada raya de estas pantallas sale de un numero que el
#  servidor manda o que se mide de la nave. Si un dato no existe, el
#  hueco se queda vacio en vez de rellenarse con algo bonito: una aguja
#  que se mueve sola es peor que un panel apagado, porque el piloto se la
#  cree.
# ============================================================

# Fosforo. Un solo tono y sus atenuaciones, como en la referencia.
const VERDE := Color(0.36, 1.0, 0.42)
const VERDE_FLOJO := Color(0.20, 0.58, 0.24)
const AMBAR := Color(1.0, 0.72, 0.18)
const ROJO := Color(1.0, 0.32, 0.22)
const FONDO := Color(0.02, 0.05, 0.03)

# "vuelo" o "nave".
var modo: String = "vuelo"
# Estado de la nave. Lo rellena Avionica cada fotograma.
var datos: Dictionary = {}

# Botones que ESTA pantalla dibuja, en pixeles del lienzo. Los rellena
# el propio dibujo y los lee Avionica para saber que hay bajo el
# puntero: asi no hay dos listas de botones que puedan desincronizarse,
# una para pintar y otra para pulsar.
var botones: Array = []
# Id del boton señalado por el puntero, o vacio.
var senalado: String = ""

var _fuente: Font
var _tam := 8


func _ready() -> void:
	_fuente = ThemeDB.fallback_font


func _draw() -> void:
	var r := size
	botones.clear()
	draw_rect(Rect2(Vector2.ZERO, r), FONDO, true)
	if modo == "vuelo":
		_dibuja_vuelo(r)
	elif modo == "avisos":
		_dibuja_avisos(r)
	elif modo == "radar":
		_dibuja_radar(r)
	else:
		_dibuja_nave(r)


# ------------------------------------------------------------
#  Utilidades de dibujo
# ------------------------------------------------------------

func _texto(pos: Vector2, txt: String, col: Color = VERDE, tam: int = 0) -> void:
	draw_string(_fuente, pos, tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1,
		tam if tam > 0 else _tam, col)


func _texto_der(x: float, y: float, txt: String, col: Color = VERDE, tam: int = 0) -> void:
	var t: int = tam if tam > 0 else _tam
	var an := _fuente.get_string_size(tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, t).x
	draw_string(_fuente, Vector2(x - an, y), tr(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, t, col)


func _marco(r: Rect2, col: Color = VERDE_FLOJO) -> void:
	draw_rect(r, col, false, 1.0)


# Cinta vertical de valores, como las de velocidad y altura de la
# referencia: una escala que se desliza detras de una ventana fija.
#
# `paso` es cada cuanto hay una marca y `por_pixel` cuanto vale un pixel.
# `lado_derecho` dice en que borde de la pantalla esta la cinta: las
# marcas y la ventana del valor miran SIEMPRE hacia el centro, que es
# donde esta la vista. En el primer intento la ventana de la velocidad
# se salia del lienzo por la izquierda y el numero -lo unico que se lee
# de un vistazo- no aparecia.
func _cinta(r: Rect2, valor: float, paso: float, por_pixel: float,
		rotulo: String, lado_derecho: bool) -> void:
	_marco(r)
	var centro: float = r.position.y + r.size.y * 0.5
	var media: float = r.size.y * 0.5 * por_pixel
	var v: float = floor((valor - media) / paso) * paso
	while v <= valor + media:
		var y: float = centro - (v - valor) / por_pixel
		if y > r.position.y + 1.0 and y < r.position.y + r.size.y - 1.0:
			var gorda: bool = fmod(absf(v), paso * 2.0) < 0.001
			var largo: float = 5.0 if gorda else 3.0
			if lado_derecho:
				# Cinta a la derecha: marcas en su borde izquierdo.
				draw_line(Vector2(r.position.x, y),
					Vector2(r.position.x + largo, y), VERDE_FLOJO, 1.0)
				if gorda:
					_texto(Vector2(r.position.x + largo + 2.0, y + 3.0),
						str(int(v)), VERDE_FLOJO, 7)
			else:
				draw_line(Vector2(r.end.x - largo, y),
					Vector2(r.end.x, y), VERDE_FLOJO, 1.0)
				if gorda:
					_texto_der(r.end.x - largo - 2.0, y + 3.0,
						str(int(v)), VERDE_FLOJO, 7)
		v += paso

	# Ventana del valor actual, hacia el centro de la pantalla.
	var an := 32.0
	var caja := Rect2(
		(r.position.x - an) if lado_derecho else r.end.x,
		centro - 7.0, an, 14.0)
	draw_rect(caja, FONDO, true)
	_marco(caja, VERDE)
	_texto_der(caja.end.x - 2.0, centro + 4.0, str(int(round(valor))), VERDE)
	_texto(Vector2(r.position.x, r.position.y - 3.0), rotulo, VERDE_FLOJO, 7)


# Barra horizontal con su rotulo. Para integridad, bodega y capacitor.
func _barra(pos: Vector2, ancho: float, fraccion: float, rotulo: String,
		col: Color = VERDE) -> void:
	var r := Rect2(pos, Vector2(ancho, 7.0))
	_marco(r)
	var f: float = clampf(fraccion, 0.0, 1.0)
	if f > 0.0:
		draw_rect(Rect2(pos + Vector2(1.0, 1.0),
			Vector2((ancho - 2.0) * f, 5.0)), col, true)
	_texto(Vector2(pos.x, pos.y - 2.0), rotulo, VERDE_FLOJO, 7)


# Boton. Se dibuja y se apunta en `botones` de una vez.
#
# `activo` es si se puede pulsar AHORA: un boton apagado se dibuja en
# tenue y no entra en la lista, asi que no se puede pulsar por mucho que
# se acierte con el puntero. Es lo que evita que la avionica ofrezca
# cosas que el servidor va a rechazar.
func _boton(r: Rect2, id: String, etiqueta: String, activo: bool,
		col: Color = VERDE) -> void:
	var c := col if activo else VERDE_FLOJO
	var encima: bool = activo and senalado == id
	if encima:
		draw_rect(r, c, true)
	else:
		draw_rect(r, FONDO, true)
	_marco(r, c)
	var t := 7
	var an := _fuente.get_string_size(tr(etiqueta), HORIZONTAL_ALIGNMENT_LEFT, -1, t).x
	draw_string(_fuente, Vector2(r.position.x + (r.size.x - an) * 0.5,
		r.position.y + r.size.y * 0.5 + 3.0), tr(etiqueta),
		HORIZONTAL_ALIGNMENT_LEFT, -1, t, FONDO if encima else c)
	if activo:
		botones.append({"id": id, "rect": r})


# ------------------------------------------------------------
#  Pantalla de VUELO
# ------------------------------------------------------------

func _dibuja_vuelo(r: Vector2) -> void:
	var velocidad := float(datos.get("velocidad", 0.0))
	var altura := float(datos.get("altura", 0.0))
	var cabeceo := float(datos.get("cabeceo", 0.0))
	var alabeo := float(datos.get("alabeo", 0.0))
	var rumbo := float(datos.get("rumbo", 0.0))

	# --- Horizonte artificial ---
	#
	# Cabeceo y alabeo respecto a la VERTICAL LOCAL del planeta, no a la
	# del mundo: sobre una esfera las dos solo coinciden en un punto.
	#
	# Todo se arma sobre UN vector, el "arriba" de la pantalla, y de el
	# salen los demas. Es la unica forma de no equivocarse con los
	# signos, que aqui son cuatro y los cuatro se pueden invertir sin que
	# nada falle: un horizonte que gira al reves parece un fallo de la
	# nave, no del instrumento.
	#
	#   - El alabeo POSITIVO es el del servidor: la vertical de la nave
	#     inclinada hacia su DERECHA, o sea la nave escorada a la
	#     IZQUIERDA. Entonces el lado izquierdo del horizonte sube.
	#     Comprobarlo importa: el mismo instrumento con el signo al reves
	#     se ve igual de bien en una foto y manda al piloto al suelo.
	#   - Con el morro ARRIBA, el horizonte BAJA en el encuadre.
	var centro := Vector2(r.x * 0.5, r.y * 0.44)
	var radio: float = minf(r.x, r.y) * 0.30
	var a := deg_to_rad(alabeo)
	var arr := Vector2(sin(a), -cos(a))
	var dir := Vector2(arr.y, -arr.x)
	var px_grado := radio / 25.0

	var horizonte := centro - arr * (cabeceo * px_grado)
	for g in [-20, -10, 0, 10, 20]:
		var largo: float = radio * (1.0 if g == 0 else 0.45)
		var c: Vector2 = horizonte + arr * (float(g) * px_grado)
		if (c - centro).length() > radio:
			continue
		draw_line(c - dir * largo, c + dir * largo,
			VERDE if g == 0 else VERDE_FLOJO, 1.0)
		if g != 0:
			# La etiqueta va al extremo por el que la escalerilla se aleja
			# del centro, y separada: pegada a la linea se leia encima de
			# ella.
			_texto(c - dir * (largo + 11.0) + Vector2(0.0, 3.0),
				str(absi(g)), VERDE_FLOJO, 7)

	# Mira fija de la nave: el unico elemento que NO se mueve, que es lo
	# que hace legible el resto.
	draw_line(centro - Vector2(9.0, 0.0), centro - Vector2(3.0, 0.0), AMBAR, 1.0)
	draw_line(centro + Vector2(3.0, 0.0), centro + Vector2(9.0, 0.0), AMBAR, 1.0)
	draw_line(centro - Vector2(0.0, 3.0), centro + Vector2(0.0, 3.0), AMBAR, 1.0)

	# --- Cintas ---
	var alto := r.y * 0.56
	var arriba := r.y * 0.16
	_cinta(Rect2(4.0, arriba, 20.0, alto), velocidad, 10.0, 0.9, "VEL", false)
	_cinta(Rect2(r.x - 24.0, arriba, 20.0, alto), altura, 50.0, 4.0, "ALT", true)

	# --- Brujula ---
	# Rumbo respecto al NORTE DEL PLANETA: su eje proyectado en el plano
	# del suelo. No es adorno: es el unico rumbo que significa algo sobre
	# un mundo redondo.
	# La caja del rumbo va DEBAJO de la escala, asi que la escala sube:
	# pegada al borde, la caja se salia del lienzo por abajo.
	var y_b := r.y - 16.0
	draw_line(Vector2(r.x * 0.22, y_b), Vector2(r.x * 0.78, y_b), VERDE_FLOJO, 1.0)
	var px_g := (r.x * 0.56) / 90.0
	var desde := int(floor((rumbo - 45.0) / 10.0)) * 10
	for i in range(11):
		var g: int = desde + i * 10
		var dg: float = fmod(float(g) - rumbo + 540.0, 360.0) - 180.0
		var x: float = r.x * 0.5 + dg * px_g
		if x < r.x * 0.22 or x > r.x * 0.78:
			continue
		var gg: int = ((g % 360) + 360) % 360
		var etiqueta := ""
		if gg == 0:
			etiqueta = "N"
		elif gg == 90:
			etiqueta = "E"
		elif gg == 180:
			etiqueta = "S"
		elif gg == 270:
			etiqueta = "O"
		draw_line(Vector2(x, y_b), Vector2(x, y_b - (4.0 if etiqueta != "" else 2.0)),
			VERDE_FLOJO, 1.0)
		if etiqueta != "":
			_texto(Vector2(x - 2.0, y_b - 5.0), etiqueta, VERDE_FLOJO, 7)
	# Indice del rumbo, con su caja: es el numero que se lee, y suelto
	# sobre la escala se confundia con las marcas.
	var caja := Rect2(r.x * 0.5 - 13.0, y_b + 2.0, 26.0, 11.0)
	draw_rect(caja, FONDO, true)
	_marco(caja, AMBAR)
	_texto(Vector2(r.x * 0.5 - 10.0, y_b + 10.0), tr("%03d") % int(round(rumbo)), AMBAR, 7)

	# --- Botones de maniobra ---
	# Debajo de las cintas, a los dos lados de la brujula: es el hueco
	# que quedaba libre y no tapa ningun instrumento.
	var posada: bool = bool(datos.get("posada", false))
	var subiendo: bool = bool(datos.get("subiendo", false))
	var motores: bool = bool(datos.get("motores", true))
	var an := 44.0
	var alto_b := 13.0
	var yb2 := r.y - 14.0
	if posada:
		_boton(Rect2(4.0, yb2, an, alto_b), "despegar", "DESPEGAR",
			bool(datos.get("motores_listos", motores)) and not subiendo)
	elif bool(datos.get("posando", false)):
		# Ya bajando: el mismo sitio pasa a ser el de abortar. Un boton
		# que dice POSAR mientras se esta posando no informa de nada.
		_boton(Rect2(4.0, yb2, an, alto_b), "abortar", "ABORTAR", true, AMBAR)
	else:
		_boton(Rect2(4.0, yb2, an, alto_b), "posar", "POSAR",
			bool(datos.get("puede_posar", false)))
	_boton(Rect2(r.x - an - 4.0, yb2, an, alto_b), "parar", "PARAR",
		motores and not posada)


# ------------------------------------------------------------
#  Pantalla de NAVE
# ------------------------------------------------------------

func _dibuja_nave(r: Vector2) -> void:
	_texto(Vector2(4.0, 9.0), str(datos.get("sitio", "")).to_upper().substr(0, 22),
		VERDE, 7)
	_texto_der(r.x - 3.0, 9.0, tr("%d cr") % int(datos.get("creditos", 0)), VERDE, 7)
	draw_line(Vector2(2.0, 12.0), Vector2(r.x - 2.0, 12.0), VERDE_FLOJO, 1.0)

	# --- Integridad, columna izquierda ---
	var y := 24.0
	var an := r.x * 0.40
	for par in [["CASCO", "casco"], ["ESCUDO", "escudo"], ["BLINDA", "blindaje"]]:
		var f := float(datos.get(par[1], 0.0)) / 100.0
		var col := VERDE
		if f < 0.30:
			col = ROJO
		_barra(Vector2(4.0, y), an, f, str(par[0]), col)
		_texto(Vector2(4.0 + an + 3.0, y + 6.0), tr("%d") % int(round(f * 100.0)),
			VERDE_FLOJO, 7)
		y += 17.0
	# El deposito (server/combustible.js) en lugar del condensador.
	var comb := float(datos.get("combustible", -1.0))
	var fc := clampf(comb / maxf(1.0, float(datos.get("combustible_max", 100.0))), 0.0, 1.0) if comb >= 0.0 else 0.0
	_barra(Vector2(4.0, y), an, fc, "COMB", ROJO if fc <= 0.2 else AMBAR)
	_texto(Vector2(4.0 + an + 3.0, y + 6.0), str(int(comb)) if comb >= 0.0 else "--",
		VERDE_FLOJO, 7)
	y += 17.0

	# --- Bodega, columna derecha ---
	# Los nombres van recortados a cuatro letras: con el nombre entero se
	# comian la barra y no se leia ni una cosa ni la otra.
	var bodega: Dictionary = datos.get("bodega", {})
	var cap: float = maxf(float(datos.get("capacidad", 1.0)), 1.0)
	var x := r.x * 0.52
	var anb := r.x * 0.30
	var yb := 24.0
	_texto(Vector2(x, yb - 5.0), tr("BODEGA %d/%d") % [
		int(datos.get("usado", 0)), int(cap)], VERDE, 7)
	yb += 9.0
	for par in [["VELD", "Feldespato"], ["SCOR", "Corindón"],
			["PYRO", "Piroxeno"], ["AGUA", "Agua Pesada"],
			["SALM", "Salmuera"], ["CRIS", "Cristal Abisal"], ["CLAT", "Clatrato de Gas"],
			["SARD", "Sardina Estelar"], ["ATUN", "Atún de Plata"], ["BACA", "Bacalao Polar"], ["CALA", "Calamar Abisal"]]:
		var v := float(bodega.get(par[1], 0.0))
		# Los del mar y la pesca solo si se llevan: no caben once barras fijas.
		if v <= 0.0 and not (str(par[0]) in ["VELD", "SCOR", "PYRO", "AGUA"]):
			continue
		_barra(Vector2(x, yb), anb, v / cap, str(par[0]))
		_texto(Vector2(x + anb + 3.0, yb + 6.0), str(int(v)), VERDE_FLOJO, 7)
		yb += 15.0

	# --- Motores ---
	# Apagar solo vale posado: apagarlos en vuelo seria un boton para
	# quedarse tirado. El servidor lo vuelve a comprobar igualmente.
	var motores: bool = bool(datos.get("motores", true))
	var posada: bool = bool(datos.get("posada", false))
	_boton(Rect2(4.0, y + 2.0, r.x * 0.38, 14.0), "motores",
		"MOTORES OFF" if motores else "MOTORES ON",
		motores == false or posada,
		AMBAR if motores else VERDE)

	# --- Objetivo, en el pie ---
	# Los creditos suben a la cabecera: aqui abajo se solapaban con la
	# distancia al objetivo, que va en la misma linea.
	var y_pie := r.y - 12.0
	draw_line(Vector2(2.0, y_pie), Vector2(r.x - 2.0, y_pie), VERDE_FLOJO, 1.0)
	var obj := str(datos.get("objetivo", ""))
	if obj == "":
		_texto(Vector2(4.0, y_pie + 9.0), "SIN OBJETIVO", VERDE_FLOJO, 7)
	else:
		_texto(Vector2(4.0, y_pie + 9.0), obj.substr(0, 20), AMBAR, 7)
		_texto_der(r.x - 3.0, y_pie + 9.0,
			tr("%d m") % int(datos.get("distancia", 0)), AMBAR, 7)


# ------------------------------------------------------------
#  Cinta de AVISOS
# ------------------------------------------------------------

# Solo avisos que se pueden justificar con un numero. Un panel que
# siempre tiene algo encendido no avisa de nada: se convierte en parte
# del decorado y se deja de mirar.
func _dibuja_avisos(r: Vector2) -> void:
	var lista: Array = []

	if bool(datos.get("perdida", false)):
		lista.append(["PERDIDA", ROJO])
	if float(datos.get("casco", 100.0)) < 30.0:
		lista.append(["CASCO", ROJO])
	# Calor de reentrada (ShipController.calor_casco).
	var calor_av := float(datos.get("calor", 0.0))
	if calor_av > 0.3:
		lista.append(["TEMP. CASCO", ROJO if calor_av > 0.65 else AMBAR])
	if float(datos.get("capacitor", 100.0)) < 20.0:
		lista.append(["CAPACITOR", AMBAR])
	var comb_av := float(datos.get("combustible", -1.0))
	if comb_av >= 0.0 and comb_av / maxf(1.0, float(datos.get("combustible_max", 100.0))) <= 0.2:
		lista.append(["COMBUST.", AMBAR])
	# Proximidad al suelo: volando, bajo y sin haber pedido posarse.
	if bool(datos.get("en_atmosfera", false)) and not bool(datos.get("posada", false)) 			and not bool(datos.get("posando", false)) 			and float(datos.get("altura", 9999.0)) < 120.0:
		lista.append(["SUELO", AMBAR])
	if float(datos.get("usado", 0.0)) >= float(datos.get("capacidad", 1.0)):
		lista.append(["BODEGA LLENA", AMBAR])
	if bool(datos.get("subiendo", false)):
		lista.append(["ASCENSOR", VERDE])
	elif bool(datos.get("posando", false)):
		lista.append(["AUTO POSADO", VERDE])
	elif bool(datos.get("puede_posar", false)):
		lista.append(["POSAR [L]", VERDE])

	if lista.is_empty():
		_texto(Vector2(4.0, r.y * 0.5 + 3.0), "SIN AVISOS", VERDE_FLOJO, 7)
		return

	# Centrados en vertical: con la lista pegada arriba, un solo aviso
	# dejaba la pantalla vacia y parecia estropeada.
	var alto := 12.0
	var y: float = (r.y - alto * lista.size()) * 0.5 + 8.0
	for av in lista:
		if y > r.y - 2.0:
			break
		var col: Color = av[1]
		_marco(Rect2(2.0, y - 8.0, r.x - 4.0, 10.0), col)
		_texto(Vector2(5.0, y), str(av[0]), col, 7)
		y += alto


# ------------------------------------------------------------
#  RADAR
# ------------------------------------------------------------

# Vista en planta, con el MORRO HACIA ARRIBA de la pantalla. Los
# contactos llegan ya en coordenadas del plano del suelo y normalizados
# al alcance: aqui solo se dibujan.
#
# Cada tipo lleva su marca, y no por adorno: en una pantalla de 190
# pixeles con quince contactos, el color no basta para distinguir una
# roca de un pirata.
func _dibuja_radar(r: Vector2) -> void:
	var centro := Vector2(r.x * 0.5, r.y * 0.5 - 3.0)
	var radio: float = minf(r.x, r.y) * 0.44

	# Anillos de alcance, en tercios.
	for f in [0.333, 0.667, 1.0]:
		draw_arc(centro, radio * f, 0.0, TAU, 48, VERDE_FLOJO, 1.0)
	draw_line(centro - Vector2(radio, 0.0), centro + Vector2(radio, 0.0),
		VERDE_FLOJO, 1.0)
	draw_line(centro - Vector2(0.0, radio), centro + Vector2(0.0, radio),
		VERDE_FLOJO, 1.0)

	# La nave, en el centro y mirando arriba.
	draw_line(centro + Vector2(0.0, -5.0), centro + Vector2(-3.0, 3.0), AMBAR, 1.0)
	draw_line(centro + Vector2(0.0, -5.0), centro + Vector2(3.0, 3.0), AMBAR, 1.0)

	var dentro := 0
	for c in datos.get("contactos", []):
		var p := Vector2(float(c.get("x", 0.0)), -float(c.get("y", 0.0)))
		var fuera: bool = p.length() > 1.0
		if fuera:
			p = p.normalized()
		else:
			dentro += 1
		var pos := centro + p * radio
		var tipo := str(c.get("tipo", ""))
		var sel: bool = bool(c.get("sel", false))
		var col := VERDE
		if tipo == "ciudad":
			col = AMBAR
		if tipo == "evento":
			col = AMBAR
		if sel:
			col = ROJO

		if fuera:
			# Fuera de alcance: solo la direccion, con una marca pegada al
			# borde. Dibujarlo como si estuviera en el anillo seria mentir
			# sobre la distancia.
			#
			# La de un EVENTO es mas larga: un cinturon esta a decenas de
			# kilometros y siempre va a salir en el borde, asi que si se
			# dibujara como los demas seria una raya mas entre las rocas
			# lejanas y no se distinguiria lo unico que hay que mirar.
			var largo: float = 7.0 if tipo == "evento" else 3.0
			draw_line(pos - p * largo, pos, col, 1.0)
			if tipo == "evento":
				draw_arc(pos - p * (largo + 3.0), 2.0, 0.0, TAU, 8, col, 1.0)
		elif tipo == "evento":
			# Un rombo con punto dentro: no se puede confundir con una
			# ciudad, que es el otro rombo.
			draw_line(pos + Vector2(0.0, -4.0), pos + Vector2(4.0, 0.0), col, 1.0)
			draw_line(pos + Vector2(4.0, 0.0), pos + Vector2(0.0, 4.0), col, 1.0)
			draw_line(pos + Vector2(0.0, 4.0), pos + Vector2(-4.0, 0.0), col, 1.0)
			draw_line(pos + Vector2(-4.0, 0.0), pos + Vector2(0.0, -4.0), col, 1.0)
			draw_rect(Rect2(pos - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), col, true)
		elif tipo == "asteroid":
			draw_rect(Rect2(pos - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), col, true)
		elif tipo == "station":
			draw_rect(Rect2(pos - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), col, false, 1.0)
		elif tipo == "stargate":
			draw_arc(pos, 3.0, 0.0, TAU, 12, col, 1.0)
		elif tipo == "ciudad":
			draw_line(pos + Vector2(0.0, -3.0), pos + Vector2(3.0, 0.0), col, 1.0)
			draw_line(pos + Vector2(3.0, 0.0), pos + Vector2(0.0, 3.0), col, 1.0)
			draw_line(pos + Vector2(0.0, 3.0), pos + Vector2(-3.0, 0.0), col, 1.0)
			draw_line(pos + Vector2(-3.0, 0.0), pos + Vector2(0.0, -3.0), col, 1.0)
		else:
			# Nave: triangulo.
			draw_line(pos + Vector2(0.0, -3.0), pos + Vector2(-3.0, 3.0), col, 1.0)
			draw_line(pos + Vector2(-3.0, 3.0), pos + Vector2(3.0, 3.0), col, 1.0)
			draw_line(pos + Vector2(3.0, 3.0), pos + Vector2(0.0, -3.0), col, 1.0)

		# Por encima o por debajo. Un radar en planta no lo dice, y es
		# justo lo que separa "lo tengo delante" de "lo tengo mil
		# unidades por debajo".
		var alto := float(c.get("alto", 0.0))
		if absf(alto) > 150.0 and not fuera:
			_texto(pos + Vector2(4.0, 2.0), "+" if alto > 0.0 else "-", col, 7)

		if sel:
			_marco(Rect2(pos - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), ROJO)

	# Alcance y cuantos hay dentro de el.
	var rango := float(datos.get("rango", 0.0))
	_texto(Vector2(3.0, 8.0), "RADAR", VERDE_FLOJO, 7)
	_texto_der(r.x - 3.0, 8.0, tr("%d km") % int(round(rango / 1000.0)), VERDE_FLOJO, 7)
	_texto(Vector2(3.0, r.y - 3.0), tr("%d CONTACTOS") % dentro, VERDE_FLOJO, 7)
	# Soltar el objetivo fijado. Solo aparece encendido si hay uno.
	_boton(Rect2(r.x - 48.0, r.y - 14.0, 44.0, 12.0), "soltar", "SOLTAR",
		str(datos.get("objetivo", "")) != "")
