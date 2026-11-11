class_name DecoGeometria
extends RefCounted

# ============================================================
#  REGLAS DE COLOCACION DE LA DECORACION, EN EL CLIENTE
#
#  Es un PORT LITERAL de server/decoracion.js. El servidor es la unica
#  autoridad -lo que queda puesto es lo que el contesta-, pero el cliente
#  necesita saber, mientras el jugador apunta, donde acabaria la pieza y
#  si el servidor la aceptaria, para pintar el fantasma en verde o en rojo
#  y pegado al muro. Sin este espejo habria que preguntarle al servidor
#  en cada fotograma.
#
#  Que dos implementaciones no diverjan lo vigila tests/deco_paridad.gd:
#  compara este archivo contra el servidor sobre miles de casos que
#  genera server/tests/deco_casos.js. Si se toca uno, hay que tocar el
#  otro, y ese banco avisa si se olvida.
#
#  TODO CON ESCALARES, NUNCA CON Vector2. Vector2 guarda simple precision
#  y el servidor trabaja en doble: una pieza de pared pegada a un muro cae
#  justo en un .xxx5 al redondear al milimetro, y con simple precision el
#  redondeo salia un milimetro distinto. Los escalares de GDScript son
#  dobles, igual que los numeros de JavaScript.
#
#  Las medidas de la casa salen de PlanetHousing, que es lo que se
#  dibuja: no se repiten aqui.
# ============================================================

const Vivienda := preload("res://scripts/PlanetHousing.gd")

const MARGEN := 0.03
const MARGEN_PARCELA := 0.30
const ALTO_PLANO := 0.06
const PUERTA_LIBRE_X_EXTRA := 0.6
const MAX_OBJETOS := 150


static func _puerta_libre_x() -> float:
	return Vivienda.PUERTA_ANCHO / 2.0 + PUERTA_LIBRE_X_EXTRA


static func _puerta_libre_z0() -> float:
	return Vivienda.FONDO / 2.0 - 1.3


static func _puerta_libre_z1() -> float:
	return Vivienda.FONDO / 2.0 + 3.5


# Math.round de JavaScript: los .5 suben, tambien los negativos. roundf de
# Godot los aleja de cero, y para -2,5 daria -3 donde el servidor da -2.
static func _redondea(v: float, decimales: float) -> float:
	return floorf(v * decimales + 0.5) / decimales


static func normaliza_giro(g: float) -> float:
	var r := fmod(g, TAU)
	if r > PI:
		r -= TAU
	if r <= -PI:
		r += TAU
	return _redondea(r, 10000.0)


# Rectangulo orientado que ocupa una pieza puesta en (x, z) con ese giro:
# centro, ejes (x local y z local) y semiextensiones, todo en escalares.
static func huella(e: Dictionary, x: float, z: float, giro: float) -> Dictionary:
	var s := sin(giro)
	var c := cos(giro)
	var cx := x
	var cz := z
	if str(e.get("montaje", "suelo")) == "pared":
		cx += -s * (float(e["fondo"]) / 2.0)
		cz += -c * (float(e["fondo"]) / 2.0)
	return {"cx": cx, "cz": cz, "exx": c, "exz": -s, "ezx": s, "ezz": c,
		"hx": float(e["ancho"]) / 2.0, "hz": float(e["fondo"]) / 2.0}


# Las cuatro esquinas como pares [x, z].
static func esquinas(r: Dictionary) -> Array:
	var out: Array = []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			out.append([
				float(r["cx"]) + float(r["exx"]) * float(r["hx"]) * sx + float(r["ezx"]) * float(r["hz"]) * sz,
				float(r["cz"]) + float(r["exz"]) * float(r["hx"]) * sx + float(r["ezz"]) * float(r["hz"]) * sz,
			])
	return out


static func _proyecta(r: Dictionary, ejex: float, ejez: float) -> Array:
	var centro: float = float(r["cx"]) * ejex + float(r["cz"]) * ejez
	var rad: float = absf(float(r["exx"]) * ejex + float(r["exz"]) * ejez) * float(r["hx"]) \
		+ absf(float(r["ezx"]) * ejex + float(r["ezz"]) * ejez) * float(r["hz"])
	return [centro - rad, centro + rad]


static func se_solapan(a: Dictionary, b: Dictionary, holgura: float) -> bool:
	var ejes := [
		[a["exx"], a["exz"]], [a["ezx"], a["ezz"]],
		[b["exx"], b["exz"]], [b["ezx"], b["ezz"]],
	]
	for eje in ejes:
		var pa := _proyecta(a, float(eje[0]), float(eje[1]))
		var pb := _proyecta(b, float(eje[0]), float(eje[1]))
		if float(pa[1]) + holgura <= float(pb[0]) or float(pb[1]) + holgura <= float(pa[0]):
			return false
	return true


static func _rect(x0: float, x1: float, z0: float, z1: float) -> Dictionary:
	return {"cx": (x0 + x1) / 2.0, "cz": (z0 + z1) / 2.0, "exx": 1.0, "exz": 0.0, "ezx": 0.0, "ezz": 1.0,
		"hx": (x1 - x0) / 2.0, "hz": (z1 - z0) / 2.0}


# --- La obra (espejo de vivienda_obra.cubierto / choca) ---

static func _obra_geo() -> GDScript:
	return load("res://scripts/ObraGeometria.gd")


# El piso de un mueble ya colocado (0 si no lo dice).
static func piso_de(o: Dictionary) -> int:
	return int(o.get("p", 0))


# Hay un suelo que se pisa en el nivel n bajo (x, z) (vivienda_obra.pisa).
static func _pisa(obra: Dictionary, x: float, z: float, n: int) -> bool:
	var celda: float = _obra_geo().CELDA
	# Con la rejilla de la obra girada, el punto se mira en su marco.
	var q: Vector2 = _obra_geo().a_rejilla(x, z, float(obra.get("rejilla", 0.0)))
	var i := int(roundf(q.x / celda))
	var j := int(roundf(q.y / celda))
	var cat: Dictionary = obra.get("cat", {})
	for p in obra.get("piezas", []):
		if str(p.get("r", "")) == "c" and int(p.get("p", -1)) == n and int(p.get("i", 0)) == i and int(p.get("j", 0)) == j:
			return bool(cat.get(str(p.get("tipo", "")), {}).get("pisable", false))
	return false


static func _bajo_techo(obra: Dictionary, r: Dictionary, n: int = 1) -> bool:
	var celda: float = _obra_geo().CELDA
	for q0 in esquinas(r):
		var q: Vector2 = _obra_geo().a_rejilla(float(q0[0]), float(q0[1]), float(obra.get("rejilla", 0.0)))
		var i := int(roundf(q.x / celda))
		var j := int(roundf(q.y / celda))
		var hay := false
		for p in obra.get("piezas", []):
			if str(p.get("r", "")) == "c" and int(p.get("p", -1)) == n and int(p.get("i", 0)) == i and int(p.get("j", 0)) == j:
				hay = true
				break
		if not hay:
			return false
	return true


# Las losas de arriba son solidas; no cuentan la del piso 0 ni la de `cuelga_de` (de la
# que cuelga una lampara de techo). Como vivienda_obra.choca.
static func _choca_obra(obra: Dictionary, r: Dictionary, y0: float, y1: float, cuelga_de: int = -1, piso: int = 0) -> String:
	var og := _obra_geo()
	var cat: Dictionary = obra.get("cat", {})
	for p in obra.get("piezas", []):
		var ep: Dictionary = cat.get(str(p.get("tipo", "")), {})
		var nivel := int(p.get("p", 0))
		if ep.is_empty() or (str(p.get("r", "")) == "c" and bool(ep.get("pisable", false)) and (nivel == 0 or nivel == cuelga_de or nivel == piso)):
			continue
		var f: Dictionary = og.forma(p, ep, float(obra.get("rejilla", 0.0)))
		var t: Array = f["tramo"]
		if not _se_cruzan_tramos(y0, y1, float(t[0]), float(t[1])):
			continue
		if se_solapan(r, f["rect"], -MARGEN):
			return str(p.get("id", ""))
	return ""


static func interior_ix() -> float:
	return Vivienda.ANCHO / 2.0 - Vivienda.GROSOR / 2.0 - MARGEN


static func interior_iz() -> float:
	return Vivienda.FONDO / 2.0 - Vivienda.GROSOR / 2.0 - MARGEN


static func _huella_de_la_casa() -> Dictionary:
	var v := Vivienda.TECHO_VUELO + MARGEN
	return _rect(-(Vivienda.ANCHO / 2.0 + v), Vivienda.ANCHO / 2.0 + v,
		-(Vivienda.FONDO / 2.0 + v), Vivienda.FONDO / 2.0 + v)


static func _zona_de_puerta() -> Dictionary:
	return _rect(-_puerta_libre_x(), _puerta_libre_x(), _puerta_libre_z0(), _puerta_libre_z1())


# El almacen de cajas detras de la casa (PlanetHousing.almacen_zona(); en el servidor, zonaDeAlmacen).
static func _zona_de_almacen() -> Dictionary:
	var z: Array = Vivienda.almacen_zona()
	return _rect(z[0], z[1], z[2], z[3])


static func dentro_del_interior(r: Dictionary) -> bool:
	var ix := interior_ix()
	var iz := interior_iz()
	for p in esquinas(r):
		if absf(float(p[0])) > ix + 1e-9 or absf(float(p[1])) > iz + 1e-9:
			return false
	return true


static func dentro_de_la_parcela(r: Dictionary, plat_r: float) -> bool:
	var radio := plat_r - MARGEN_PARCELA
	for p in esquinas(r):
		if sqrt(float(p[0]) * float(p[0]) + float(p[1]) * float(p[1])) > radio:
			return false
	return true


# Las cuatro paredes por su cara interior: punto de la superficie (px, pz),
# normal que mira al interior (nx, nz), eje a lo largo del muro (tx, tz) y
# largo util.
static func paredes() -> Array:
	var ix := interior_ix()
	var iz := interior_iz()
	return [
		{"nombre": "fondo", "nx": 0.0, "nz": 1.0, "px": 0.0, "pz": -(iz + MARGEN), "tx": 1.0, "tz": 0.0, "largo": 2.0 * ix},
		{"nombre": "puerta", "nx": 0.0, "nz": -1.0, "px": 0.0, "pz": iz + MARGEN, "tx": 1.0, "tz": 0.0, "largo": 2.0 * ix},
		{"nombre": "izquierda", "nx": 1.0, "nz": 0.0, "px": -(ix + MARGEN), "pz": 0.0, "tx": 0.0, "tz": 1.0, "largo": 2.0 * iz},
		{"nombre": "derecha", "nx": -1.0, "nz": 0.0, "px": ix + MARGEN, "pz": 0.0, "tx": 0.0, "tz": 1.0, "largo": 2.0 * iz},
	]


# Giro con el que el frente de un modelo (-z local) mira a (nx, nz).
static func giro_hacia(nx: float, nz: float) -> float:
	return normaliza_giro(atan2(-nx, -nz))


static func ajusta_a_pared(e: Dictionary, x: float, z: float) -> Dictionary:
	var mejor: Dictionary = {}
	var mejor_d := INF
	for w in paredes():
		var d := absf((x - float(w["px"])) * float(w["nx"]) + (z - float(w["pz"])) * float(w["nz"]))
		if d < mejor_d:
			mejor_d = d
			mejor = w
	var w := mejor
	var t0: float = (x - float(w["px"])) * float(w["tx"]) + (z - float(w["pz"])) * float(w["tz"])
	var medio: float = float(e["ancho"]) / 2.0
	var util: float = float(w["largo"]) / 2.0 - medio
	if util < 0.0:
		return {"ok": false, "motivo": "no_cabe"}
	var t := maxf(-util, minf(util, t0))
	if str(w["nombre"]) == "puerta":
		var libre := Vivienda.PUERTA_ANCHO / 2.0 + 0.15 + medio
		if absf(t) < libre:
			t = (1.0 if t0 >= 0.0 else -1.0) * libre
			if absf(t) > util:
				return {"ok": false, "motivo": "puerta"}
	return {
		"ok": true,
		"x": _redondea(float(w["px"]) + float(w["tx"]) * t, 1000.0),
		"z": _redondea(float(w["pz"]) + float(w["tz"]) * t, 1000.0),
		"giro": giro_hacia(float(w["nx"]), float(w["nz"])),
		"pared": str(w["nombre"]),
	}


# Base (altura del origen del modelo sobre la cubierta) de una pieza YA colocada.
static func base_de(o: Dictionary) -> float:
	var y = o.get("y", 0.0)
	return float(y) if (y is float or y is int) else 0.0


static func _se_cruzan_tramos(a0: float, a1: float, b0: float, b1: float) -> bool:
	return a1 > b0 + 1e-6 and b1 > a0 + 1e-6


# Ids de todo lo que hay apoyado, directa o indirectamente, sobre `id`.
static func descendientes(objetos: Array, id: String) -> Dictionary:
	var fuera := {}
	var cola: Array = [id]
	while cola.size() > 0:
		var actual: String = str(cola.pop_back())
		for o in objetos:
			var oid := str(o.get("id", ""))
			if str(o.get("sobre", "")) == actual and not fuera.has(oid) and oid != id:
				fuera[oid] = true
				cola.append(oid)
	return fuera


# Lo que sostiene a `id`, y lo que sostiene a eso, hasta el suelo (incluido `id`).
static func ancestros(objetos: Array, id: String) -> Dictionary:
	var arriba := {}
	var actual := id
	while actual != "" and not arriba.has(actual):
		arriba[actual] = true
		var siguiente := ""
		for o in objetos:
			if str(o.get("id", "")) == actual:
				siguiente = str(o.get("sobre", ""))
		actual = siguiente
	return arriba


# El punto (x, z) cae dentro de `s` (un rectangulo orientado)?
static func contiene(s: Dictionary, x: float, z: float) -> bool:
	var dx: float = x - float(s["cx"])
	var dz: float = z - float(s["cz"])
	var a: float = dx * float(s["exx"]) + dz * float(s["exz"])
	var b: float = dx * float(s["ezx"]) + dz * float(s["ezz"])
	return absf(a) <= float(s["hx"]) and absf(b) <= float(s["hz"])


# Decide si una pieza puede ir ahi y devuelve donde va DE VERDAD. `objetos`
# son los que ya hay en la casa; `excluye_id`, la que se esta moviendo -y con
# ella lo que lleva encima-. Una pieza de suelo `apoyable` que cae ENTERA dentro
# de la cara superior de otra con `superficie` se queda encima de ella.
# `obra`: {estilo, piezas, cat, p} de la casa, para la obra levantada a mano (vivienda_obra.js):
# sus paredes son solidas, en la parcela vacia (estilo obra) dentro es lo que tiene techo, y
# `p` es el piso donde va el mueble (0 la planta baja). La `y` que devuelve es absoluta.
static func valida(catalogo: Dictionary, objetos: Array, tipo: String,
		x: float, z: float, giro: float, excluye_id: String, plat_r: float, obra: Dictionary = {}) -> Dictionary:
	if not catalogo.has(tipo):
		return {"ok": false, "motivo": "objeto_desconocido"}
	var e: Dictionary = catalogo[tipo]
	# Las piezas de nave van en la nave (DecoNave): la misma regla que decoracion.js.
	if str(e.get("ambito", "")) == "nave":
		return {"ok": false, "motivo": "solo_nave"}
	if is_nan(x) or is_nan(z) or is_nan(giro) or is_inf(x) or is_inf(z) or is_inf(giro):
		return {"ok": false, "motivo": "posicion_invalida"}
	if absf(x) > 60.0 or absf(z) > 60.0:
		return {"ok": false, "motivo": "fuera_de_parcela"}

	var px := x
	var pz := z
	var pg := normaliza_giro(giro)
	var montaje := str(e.get("montaje", "suelo"))
	var piso := int(obra.get("p", 0))
	if piso < 0 or piso > int(obra.get("pisos", 4)):
		return {"ok": false, "motivo": "piso_invalido"}
	var en_obra := str(obra.get("estilo", "")) == "obra" or piso > 0
	var alto_piso: float = _obra_geo().ALTO
	var base0 := piso * alto_piso
	if en_obra and montaje == "pared":
		return {"ok": false, "motivo": "sin_paredes"}

	if montaje == "pared":
		var aj := ajusta_a_pared(e, x, z)
		if not bool(aj["ok"]):
			return aj
		px = float(aj["x"])
		pz = float(aj["z"])
		pg = float(aj["giro"])
	else:
		px = _redondea(px, 1000.0)
		pz = _redondea(pz, 1000.0)

	var r := huella(e, px, pz, pg)
	var ambito := str(e.get("ambito", "interior"))
	var propios: Dictionary = descendientes(objetos, excluye_id) if excluye_id != "" else {}
	var e_alto := float(e["alto"])
	var e_elev := float(e.get("elevacion", 0.0))

	# Sobre que se apoya, si es que se apoya en algo.
	var sobre := ""
	var y := base0
	if montaje == "suelo" and bool(e.get("apoyable", false)):
		for o in objetos:
			var oid := str(o.get("id", ""))
			if oid == excluye_id or propios.has(oid):
				continue
			if piso_de(o) != piso:
				continue
			var eo0: Variant = catalogo.get(str(o.get("tipo", "")))
			if eo0 == null:
				continue
			var eo: Dictionary = eo0
			if not (float(eo.get("superficie", 0.0)) > 0.0) or str(eo.get("montaje", "suelo")) != "suelo":
				continue
			if not contiene(huella(eo, float(o["x"]), float(o["z"]), float(o["giro"])), px, pz):
				continue
			var cima: float = base_de(o) + float(eo["superficie"])
			if sobre == "" or cima > y:
				sobre = oid
				y = cima
		y = _redondea(y, 1000.0)

	var dentro := false
	if piso > 0 and montaje != "techo":
		for q in esquinas(r):
			if not _pisa(obra, float(q[0]), float(q[1]), piso):
				return {"ok": false, "motivo": "sin_suelo"}
	if montaje == "pared":
		pass
	elif en_obra:
		dentro = _bajo_techo(obra, r, piso + 1)
		if montaje == "techo" and not dentro:
			return {"ok": false, "motivo": "fuera_del_interior"}
		if montaje != "techo":
			var en_parcela := dentro_de_la_parcela(r, plat_r)
			if ambito == "interior" and not dentro:
				return {"ok": false, "motivo": "solo_interior"}
			if ambito == "exterior" and not en_parcela:
				return {"ok": false, "motivo": "solo_exterior"}
			if ambito == "ambos" and not dentro and not en_parcela:
				return {"ok": false, "motivo": "fuera_de_sitio"}
			if piso == 0 and sobre == "" and not dentro and se_solapan(r, _zona_de_almacen(), 0.0):
				return {"ok": false, "motivo": "almacen"}
	elif montaje == "techo":
		dentro = dentro_del_interior(r)
		if not dentro:
			return {"ok": false, "motivo": "fuera_del_interior"}
	else:
		dentro = dentro_del_interior(r)
		var fuera := dentro_de_la_parcela(r, plat_r) and not se_solapan(r, _huella_de_la_casa(), 0.0)
		if ambito == "interior" and not dentro:
			return {"ok": false, "motivo": "solo_interior"}
		if ambito == "exterior" and not fuera:
			return {"ok": false, "motivo": "solo_exterior"}
		if ambito == "ambos" and not dentro and not fuera:
			return {"ok": false, "motivo": "fuera_de_sitio"}
		if sobre == "" and e_alto >= ALTO_PLANO and se_solapan(r, _zona_de_puerta(), 0.0):
			return {"ok": false, "motivo": "puerta"}
		if sobre == "" and not dentro and se_solapan(r, _zona_de_almacen(), 0.0):
			return {"ok": false, "motivo": "almacen"}

	# Una pila no puede tocar el techo. Bajo un techo levantado, el techo es la cara de abajo
	# de la losa de encima, y no cabe nada mas alto (apilado o no).
	var techo := base0 + alto_piso - float(_obra_geo().GROSOR_SUELO) - MARGEN if en_obra else Vivienda.ALTO_PARED - MARGEN
	if en_obra and dentro and montaje == "suelo" and y + e_alto > techo:
		return {"ok": false, "motivo": "demasiado_alto", "con": sobre}
	if sobre != "" and dentro and y + e_alto > techo:
		return {"ok": false, "motivo": "demasiado_alto", "con": sobre}

	# Al mover una pieza con cosas encima, la pila entera tiene que seguir cabiendo
	# bajo el techo en el sitio nuevo.
	if excluye_id != "" and propios.size() > 0 and dentro:
		var dy := 0.0
		for o in objetos:
			if str(o.get("id", "")) == excluye_id:
				dy = _redondea(y - base_de(o), 1000.0)
		for o in objetos:
			var oid := str(o.get("id", ""))
			if not propios.has(oid):
				continue
			var eo2: Variant = catalogo.get(str(o.get("tipo", "")))
			if eo2 != null and base_de(o) + dy + float((eo2 as Dictionary)["alto"]) > techo:
				return {"ok": false, "motivo": "demasiado_alto", "con": oid}

	if montaje != "pared" and not obra.is_empty():
		var con := _choca_obra(obra, r, y + e_elev, y + e_alto, piso + 1 if montaje == "techo" else -1, piso)
		if con != "":
			return {"ok": false, "motivo": "obra", "con": con}

	var bajo: Dictionary = ancestros(objetos, sobre) if sobre != "" else {}
	var m0 := y + e_elev
	var m1 := y + e_alto
	for o in objetos:
		var oid := str(o.get("id", ""))
		if oid == excluye_id or propios.has(oid) or bajo.has(oid):
			continue
		var eo1: Variant = catalogo.get(str(o.get("tipo", "")))
		if eo1 == null:
			continue
		var eod: Dictionary = eo1
		if str(eod.get("montaje", "suelo")) != montaje:
			continue
		var ob := base_de(o)
		if float(eod["alto"]) < ALTO_PLANO and ob == piso_de(o) * alto_piso:
			continue
		if e_alto < ALTO_PLANO and y == base0:
			continue
		if not _se_cruzan_tramos(m0, m1, ob + float(eod.get("elevacion", 0.0)), ob + float(eod["alto"])):
			continue
		if se_solapan(r, huella(eod, float(o["x"]), float(o["z"]), float(o["giro"])), -MARGEN):
			return {"ok": false, "motivo": "ocupado", "con": oid}
	return {"ok": true, "x": px, "z": pz, "giro": pg, "y": y, "sobre": sobre, "p": piso}
