extends RefCounted

# ============================================================
#  OBRA: COPIA DE LAS REGLAS DEL SERVIDOR (server/vivienda_obra.js)
#
#  El servidor decide si una pieza de la casa hecha a mano va o no va;
#  esta copia solo sirve para pintar el fantasma en verde o en rojo
#  mientras se apunta. tests/obra_paridad.gd repite con este codigo los
#  casos que server/tests/obra_casos.js le pidio al servidor y exige la
#  misma respuesta: si alguien cambia una regla en un lado y no en el
#  otro, falla.
#
#  Mismas coordenadas que los muebles (locales a la casa, +z hacia la
#  puerta) y mismas ranuras: c (celda, suelos y tejados), v (volumen:
#  escalera, columna), bx/bz (bordes: paredes) y l (libres). El giro de
#  las de rejilla se guarda en cuartos de vuelta; el de las libres, en
#  radianes.
#
#  REJILLA GIRADA: si la casa trae `rejilla` (rad), las piezas van en ese
#  marco y forma(p, e, g) las pasa a coordenadas de la casa, como el servidor.
#
#  `cat`: el catalogo de s_obra_catalog, por id. `cfg`: {voladizo, pisos}
#  (los ajustes obra_voladizo y obra_pisos).
# ============================================================

const Deco := preload("res://scripts/DecoGeometria.gd")

const CELDA := 3.0
const ALTO := 3.0
const GROSOR_PARED := 0.2
const GROSOR_SUELO := 0.15
const MARGEN_PARCELA := 0.3
const MARGEN := 0.03


# De la rejilla a la casa (como Basis(UP, g)) y al reves. Como vivienda_obra.aCasa / aRejilla.
static func a_casa(x: float, z: float, g: float) -> Vector2:
	if g == 0.0:
		return Vector2(x, z)
	var c := cos(g)
	var s := sin(g)
	return Vector2(x * c + z * s, -x * s + z * c)


static func a_rejilla(x: float, z: float, g: float) -> Vector2:
	if g == 0.0:
		return Vector2(x, z)
	var c := cos(g)
	var s := sin(g)
	return Vector2(x * c - z * s, x * s + z * c)


static func rejilla_de(casa: Dictionary) -> float:
	return float(casa.get("rejilla", 0.0))


static func _r3(v: float) -> float:
	return roundf(v * 1000.0) / 1000.0


static func normaliza_giro(g: float) -> float:
	var r := fmod(g, TAU)
	if r < 0.0:
		r += TAU
	return _r3(r)


static func cuarto(g: float) -> int:
	return ((int(roundf(g / (PI / 2.0))) % 4) + 4) % 4


# [di, dj] de la celda que queda delante (-z local) con `g` cuartos de vuelta.
static func delante(g: int) -> Vector2i:
	return [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)][((g % 4) + 4) % 4]


static func celdas_de(p: Dictionary, e: Dictionary) -> Array:
	var out: Array = [Vector2i(int(p["i"]), int(p["j"]))]
	if int(e.get("celdas", 1)) > 1:
		out.append(out[0] + delante(int(p.get("giro", 0))))
	return out


# Centro y giro con que se DIBUJA una pieza (y se apunta su fantasma), en
# coordenadas de la casa.
static func transform_de(p: Dictionary) -> Transform3D:
	var r := str(p["r"])
	var y := int(p["p"]) * ALTO
	if r == "l":
		return Transform3D(Basis(Vector3.UP, float(p.get("giro", 0.0))), Vector3(float(p["x"]), y, float(p["z"])))
	var i := int(p["i"])
	var j := int(p["j"])
	var g := int(p.get("giro", 0))
	if r == "bx":
		return Transform3D(Basis(Vector3.UP, PI / 2.0 + g * PI / 2.0), Vector3((i + 0.5) * CELDA, y, j * CELDA))
	if r == "bz":
		return Transform3D(Basis(Vector3.UP, g * PI / 2.0), Vector3(i * CELDA, y, (j + 0.5) * CELDA))
	return Transform3D(Basis(Vector3.UP, g * PI / 2.0), Vector3(i * CELDA, y, j * CELDA))


# Rectangulo en planta y tramo de altura [y0, y1], como forma() del servidor.
static func forma(p: Dictionary, e: Dictionary, g: float = 0.0) -> Dictionary:
	var r := str(p["r"])
	var base := int(p["p"]) * ALTO
	var cx: float
	var cz: float
	var giro: float
	if r == "l":
		cx = float(p["x"]); cz = float(p["z"]); giro = float(p.get("giro", 0.0))
	elif r == "bx":
		cx = (int(p["i"]) + 0.5) * CELDA; cz = int(p["j"]) * CELDA; giro = PI / 2.0
	elif r == "bz":
		cx = int(p["i"]) * CELDA; cz = (int(p["j"]) + 0.5) * CELDA; giro = 0.0
	else:
		cx = int(p["i"]) * CELDA; cz = int(p["j"]) * CELDA; giro = int(p.get("giro", 0)) * PI / 2.0
	var fondo := float(e["fondo"])
	var rx := cx
	var rz := cz
	if r == "v" and int(e.get("celdas", 1)) > 1:
		var d := delante(int(p.get("giro", 0)))
		rx += d.x * CELDA / 2.0
		rz += d.y * CELDA / 2.0
		fondo = fondo * int(e["celdas"])
	# Con la rejilla girada (`g`), a coordenadas de la casa.
	if g != 0.0:
		var q := a_casa(rx, rz, g)
		rx = q.x
		rz = q.y
		giro += g
	var rect := Deco.huella({"ancho": float(e["ancho"]), "fondo": fondo, "montaje": "suelo"}, rx, rz, giro)
	var tramo: Array
	if r == "c" and bool(e.get("pisable", false)):
		tramo = [base - GROSOR_SUELO, base]
	else:
		tramo = [base + float(e.get("elevacion", 0.0)), base + float(e["alto"])]
	return {"rect": rect, "tramo": tramo}


static func _cruzan(a: Array, b: Array) -> bool:
	return float(a[1]) > float(b[0]) + 1e-6 and float(b[1]) > float(a[0]) + 1e-6


# ------------------------------------------------------------
#  Apoyo
# ------------------------------------------------------------

static func clave(r: String, i: int, j: int, p: int) -> String:
	return "%s:%d:%d:%d" % [r, i, j, p]


static func indice(cat: Dictionary, piezas: Array) -> Dictionary:
	var m := {}
	for p in piezas:
		var r := str(p["r"])
		if r == "l":
			continue
		if r == "v":
			for c in celdas_de(p, cat.get(str(p["tipo"]), {})):
				m[clave("v", c.x, c.y, int(p["p"]))] = p
		else:
			m[clave(r, int(p["i"]), int(p["j"]), int(p["p"]))] = p
	return m


static func _sostiene(cat: Dictionary, ix: Dictionary, k: String) -> bool:
	if not ix.has(k):
		return false
	return bool(cat.get(str(ix[k]["tipo"]), {}).get("sostiene", false))


static func _pisable(cat: Dictionary, ix: Dictionary, i: int, j: int, n: int) -> bool:
	var k := clave("c", i, j, n)
	if not ix.has(k):
		return false
	return bool(cat.get(str(ix[k]["tipo"]), {}).get("pisable", false))


static func _apoyo_directo(cat: Dictionary, ix: Dictionary, i: int, j: int, n: int) -> bool:
	var q := n - 1
	return _sostiene(cat, ix, clave("bx", i, j, q)) or _sostiene(cat, ix, clave("bx", i - 1, j, q)) \
		or _sostiene(cat, ix, clave("bz", i, j, q)) or _sostiene(cat, ix, clave("bz", i, j - 1, q)) \
		or _sostiene(cat, ix, clave("v", i, j, q))


static func _celdas_firmes(cat: Dictionary, ix: Dictionary, piezas: Array, n: int, voladizo: int) -> Dictionary:
	var firmes := {}
	var cola: Array = []
	for p in piezas:
		if str(p["r"]) != "c" or int(p["p"]) != n:
			continue
		if n == 0 or _apoyo_directo(cat, ix, int(p["i"]), int(p["j"]), n):
			firmes["%d:%d" % [int(p["i"]), int(p["j"])]] = 0
			cola.append(p)
	while not cola.is_empty():
		var a: Dictionary = cola.pop_front()
		var d: int = firmes["%d:%d" % [int(a["i"]), int(a["j"])]]
		if d >= voladizo:
			continue
		if not bool(cat.get(str(a["tipo"]), {}).get("pisable", false)):
			continue
		for dd: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ni := int(a["i"]) + dd.x
			var nj := int(a["j"]) + dd.y
			var k := "%d:%d" % [ni, nj]
			if firmes.has(k):
				continue
			var kb := clave("c", ni, nj, n)
			if not ix.has(kb):
				continue
			firmes[k] = d + 1
			cola.append(ix[kb])
	return firmes


static func se_aguanta(cat: Dictionary, p: Dictionary, piezas: Array, voladizo: int, ix: Dictionary = {}, cache: Dictionary = {}) -> bool:
	var n := int(p["p"])
	if n == 0:
		return true
	if ix.is_empty():
		ix = indice(cat, piezas)
	var r := str(p["r"])
	if r == "c":
		if not cache.has(n):
			cache[n] = _celdas_firmes(cat, ix, piezas, n, voladizo)
		return (cache[n] as Dictionary).has("%d:%d" % [int(p["i"]), int(p["j"])])
	if r == "v":
		for c in celdas_de(p, cat.get(str(p["tipo"]), {})):
			if not _pisable(cat, ix, c.x, c.y, n):
				return false
		return true
	var i := int(p.get("i", 0))
	var j := int(p.get("j", 0))
	if r == "bx":
		return _pisable(cat, ix, i, j, n) or _pisable(cat, ix, i + 1, j, n) or _sostiene(cat, ix, clave("bx", i, j, n - 1))
	if r == "bz":
		return _pisable(cat, ix, i, j, n) or _pisable(cat, ix, i, j + 1, n) or _sostiene(cat, ix, clave("bz", i, j, n - 1))
	return _pisable(cat, ix, int(roundf(float(p["x"]) / CELDA)), int(roundf(float(p["z"]) / CELDA)), n)


# Ids de lo que quedaria en el aire con estas piezas.
static func sueltas(cat: Dictionary, piezas: Array, voladizo: int) -> Array:
	var ix := indice(cat, piezas)
	var cache := {}
	var out: Array = []
	for p in piezas:
		if not se_aguanta(cat, p, piezas, voladizo, ix, cache):
			out.append(str(p["id"]))
	return out


# ------------------------------------------------------------
#  Validacion
# ------------------------------------------------------------

# Lo que propone el cliente, normalizado: {ok, pieza} o {ok:false, motivo}.
static func candidata(cat: Dictionary, acabados: Array, d: Dictionary, pisos: int) -> Dictionary:
	var tipo := str(d.get("tipo", ""))
	if not cat.has(tipo):
		return {"ok": false, "motivo": "pieza_desconocida"}
	var e: Dictionary = cat[tipo]
	var acab := str(d.get("acabado", "piedra"))
	if not acabados.has(acab):
		return {"ok": false, "motivo": "acabado_desconocido"}
	var ranura := str(e["ranura"])
	var pv = d.get("p", 0)
	if not (pv is int or (pv is float and pv == floorf(pv))):
		return {"ok": false, "motivo": "piso_invalido"}
	var p := int(pv)
	if p < 0 or p >= pisos + (1 if ranura == "celda" else 0):
		return {"ok": false, "motivo": "piso_invalido"}
	var giro := float(d.get("giro", 0.0))
	if ranura == "libre":
		return {"ok": true, "pieza": {"tipo": tipo, "acabado": acab, "r": "l",
			"x": _r3(float(d.get("x", 0.0))), "z": _r3(float(d.get("z", 0.0))), "p": p, "giro": normaliza_giro(giro)}}
	var iv = d.get("i", 0)
	var jv = d.get("j", 0)
	if not ((iv is int or (iv is float and iv == floorf(iv))) and (jv is int or (jv is float and jv == floorf(jv)))):
		return {"ok": false, "motivo": "posicion_invalida"}
	var i := int(iv)
	var j := int(jv)
	if absi(i) > 20 or absi(j) > 20:
		return {"ok": false, "motivo": "posicion_invalida"}
	var r := ""
	if ranura == "celda":
		r = "c"
	elif ranura == "volumen":
		r = "v"
	else:
		var lado := str(d.get("lado", ""))
		r = "bx" if lado == "x" else ("bz" if lado == "z" else "")
		if r == "":
			return {"ok": false, "motivo": "posicion_invalida"}
	var g := cuarto(giro)
	return {"ok": true, "pieza": {"tipo": tipo, "acabado": acab, "r": r, "i": i, "j": j, "p": p,
		"giro": (g % 2) * 2 if r.begins_with("b") else g}}


# `casa`: {platformRadius, estilo, objetos, piezas}; `deco_cat`: el catalogo de muebles.
static func valida(cat: Dictionary, deco_cat: Dictionary, casa: Dictionary, pieza: Dictionary, voladizo: int, excluye_id: String = "") -> Dictionary:
	var tipo := str(pieza["tipo"])
	if not cat.has(tipo):
		return {"ok": false, "motivo": "pieza_desconocida"}
	var e: Dictionary = cat[tipo]
	var piezas: Array = []
	for o in casa.get("piezas", []):
		if str(o.get("id", "")) != excluye_id:
			piezas.append(o)
	var G := rejilla_de(casa)
	var f := forma(pieza, e, G)
	var rect: Dictionary = f["rect"]
	var tramo: Array = f["tramo"]

	var radio := float(casa.get("platformRadius", 20.0)) - MARGEN_PARCELA
	for q in Deco.esquinas(rect):
		if sqrt(float(q[0]) * float(q[0]) + float(q[1]) * float(q[1])) > radio + 1e-6:
			return {"ok": false, "motivo": "fuera_de_parcela"}

	var r := str(pieza["r"])
	if r != "l":
		var ix := indice(cat, piezas)
		var celdas: Array = celdas_de(pieza, e) if r == "v" else [Vector2i(int(pieza["i"]), int(pieza["j"]))]
		for c in celdas:
			var k := clave(r, c.x, c.y, int(pieza["p"]))
			if ix.has(k):
				return {"ok": false, "motivo": "ocupado", "con": str(ix[k]["id"])}
		if r == "c" and int(pieza["p"]) > 0:
			var kv := clave("v", int(pieza["i"]), int(pieza["j"]), int(pieza["p"]) - 1)
			if ix.has(kv) and str(ix[kv]["tipo"]) == "escalera":
				return {"ok": false, "motivo": "hueco_de_escalera", "con": str(ix[kv]["id"])}
		if r == "v" and tipo == "escalera":
			for c in celdas:
				var ka := clave("c", c.x, c.y, int(pieza["p"]) + 1)
				if ix.has(ka):
					return {"ok": false, "motivo": "hueco_de_escalera", "con": str(ix[ka]["id"])}

	var suelo := r == "c" and bool(e.get("pisable", false))
	# Lo que va a ras o por debajo (un suelo, una losa suelta) se pisa: no tapa la puerta.
	var plana := suelo or float(tramo[1]) <= int(pieza["p"]) * ALTO + 0.05
	var con_casa := str(casa.get("estilo", "basica")) != "obra"
	var a_ras := float(tramo[0]) < 0.5
	if con_casa and Deco.se_solapan(rect, Deco._huella_de_la_casa(), 0.0):
		return {"ok": false, "motivo": "casa"}
	if con_casa and a_ras and not plana and Deco.se_solapan(rect, Deco._zona_de_puerta(), 0.0):
		return {"ok": false, "motivo": "puerta"}
	if a_ras and Deco.se_solapan(rect, Deco._zona_de_almacen(), 0.0):
		return {"ok": false, "motivo": "almacen"}

	# Los muebles, en cualquier piso (su `y` es absoluta); solo no cuenta la losa del piso 0.
	if not (suelo and int(pieza["p"]) == 0):
		for o in casa.get("objetos", []):
			var eo: Dictionary = deco_cat.get(str(o.get("tipo", "")), {})
			if eo.is_empty() or str(eo.get("montaje", "suelo")) == "pared":
				continue
			if str(eo.get("montaje", "")) == "techo" and suelo and int(pieza["p"]) == int(o.get("p", 0)) + 1:
				continue
			if suelo and int(pieza["p"]) == int(o.get("p", 0)):
				continue
			var b := float(o.get("y", 0.0))
			if not _cruzan(tramo, [b + float(eo.get("elevacion", 0.0)), b + float(eo["alto"])]):
				continue
			if Deco.se_solapan(rect, Deco.huella(eo, float(o["x"]), float(o["z"]), float(o.get("giro", 0.0))), -MARGEN):
				return {"ok": false, "motivo": "mueble", "con": str(o.get("id", ""))}

	for o in piezas:
		var ro := str(o["r"])
		if r != "l" and ro != "l":
			continue
		var eo: Dictionary = cat.get(str(o["tipo"]), {})
		if eo.is_empty():
			continue
		if (ro == "c" and bool(eo.get("pisable", false))) or suelo:
			continue
		var fo := forma(o, eo, G)
		if not _cruzan(tramo, fo["tramo"]):
			continue
		if Deco.se_solapan(rect, fo["rect"], -MARGEN):
			return {"ok": false, "motivo": "ocupado", "con": str(o["id"])}

	var con_ella := piezas.duplicate()
	con_ella.append(pieza)
	if not se_aguanta(cat, pieza, con_ella, voladizo):
		return {"ok": false, "motivo": "sin_apoyo"}
	return {"ok": true}


# Lo que dice el motivo de un rechazo, para el jugador.
static func motivo_legible(m: String) -> String:
	match m:
		"ocupado": return "Ahí ya hay otra pieza."
		"sin_apoyo": return "Se caería: necesita una pared, una columna o un suelo debajo."
		"hueco_de_escalera": return "Ese es el hueco de la escalera."
		"fuera_de_parcela": return "Fuera de la zona allanada de la parcela."
		"casa": return "Ahí está la casa."
		"puerta": return "Tapa la puerta de la casa."
		"almacen": return "Ahí van los palés del almacén."
		"mueble": return "Ahí hay un mueble."
		"faltan_materiales": return "Faltan materiales."
		"obra_llena": return "La parcela no admite más piezas."
		"sin_llave": return "No tienes llave de obra de esta casa."
		"no_es_tuya": return "Solo el dueño puede hacer eso."
		"sostiene": return "Sostiene otras piezas: quita primero las de encima."
		"estas_lejos": return "Estás demasiado lejos."
		"no_estas_a_pie": return "Tienes que estar a pie."
		"piso_invalido": return "No se puede construir tan alto."
	return m
