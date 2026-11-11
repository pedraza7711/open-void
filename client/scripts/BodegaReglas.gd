extends RefCounted

# ============================================================
#  REGLAS DE ESTIBA DE LA BODEGA (copia de server/bodegas.js)
#
#  Las usa el fantasma de CargaAPie.gd para pintarse de verde o de rojo
#  antes de que el servidor conteste. Tienen que decir lo mismo que
#  Bodegas.validaCaja: si aqui sale verde y alli rojo, el jugador ve un
#  fantasma que miente. Mismas cifras, mismo orden de comprobaciones:
#
#   - la planta dentro de una zona de carga (bodega o compartimento);
#   - el peso total de la bodega hasta pesoMax;
#   - la altura la pone la GRAVEDAD: la caja se apoya en lo mas alto que pisa;
#   - sin pasar del techo de la zona;
#   - apoyada al menos en un 70 % de su base;
#   - nada encima de una fragil;
#   - cada caja aguanta encima hasta 4 veces su peso.
#
#  Los giros van a cuartos de vuelta (0..3).
# ============================================================

const SUELO := 0.08
const APOYO_MINIMO := 0.70
const CARGA_MAXIMA := 4.0
const TOLERANCIA := 0.01
const HOLGURA_ZONA := 0.02


static func cuarto_de(giro: float) -> int:
	var q := int(round(giro / (PI / 2.0)))
	return ((q % 4) + 4) % 4


# Caja alineada {min: Vector3, max: Vector3} de una caja de medidas m
# (ancho, alto, fondo) con el centro de la base en (x, y, z).
static func aabb(m: Vector3, x: float, y: float, z: float, cuarto: int) -> Dictionary:
	var rot := cuarto % 2 == 1
	var ax := (m.z if rot else m.x) * 0.5
	var az := (m.x if rot else m.z) * 0.5
	return {"min": Vector3(x - ax, y, z - az), "max": Vector3(x + ax, y + m.y, z + az)}


static func _solapan_planta(a: Dictionary, b: Dictionary) -> bool:
	var t := TOLERANCIA
	return a["min"].x < b["max"].x - t and a["max"].x > b["min"].x + t \
		and a["min"].z < b["max"].z - t and a["max"].z > b["min"].z + t


static func _area_comun(a: Dictionary, b: Dictionary) -> float:
	var dx: float = minf(a["max"].x, b["max"].x) - maxf(a["min"].x, b["min"].x)
	var dz: float = minf(a["max"].z, b["max"].z) - maxf(a["min"].z, b["min"].z)
	return dx * dz if dx > 0.0 and dz > 0.0 else 0.0


static func _zona(carga: Dictionary, r: Dictionary) -> Dictionary:
	var h := HOLGURA_ZONA
	for z in carga.get("zonas", []):
		var q: Array = z.get("r", [0, 0, 0, 0])
		if r["min"].x >= float(q[0]) - h and r["max"].x <= float(q[1]) + h \
				and r["min"].z >= float(q[2]) - h and r["max"].z <= float(q[3]) + h:
			return z
	return {}


# ¿Cabe `caja` con su centro en (x, z) y ese giro? `en_bodega`: las cajas ya
# colocadas (diccionarios del servidor). Devuelve {ok, motivo, y, cuarto, zona}.
static func valida(carga: Dictionary, en_bodega: Array, caja: Dictionary, x: float, z: float,
		giro: float, medidas: Callable) -> Dictionary:
	if carga.is_empty():
		return {"ok": false, "motivo": "sin_bodega"}
	var cuarto := cuarto_de(giro)
	var m: Vector3 = medidas.call(str(caja.get("talla", "M")))
	var base := aabb(m, x, 0.0, z, cuarto)
	var zona := _zona(carga, base)
	if zona.is_empty():
		return {"ok": false, "motivo": "fuera_de_la_bodega"}
	var kg := float(caja.get("kg", 0.0))
	for o in en_bodega:
		if str(o.get("id", "")) != str(caja.get("id", "")):
			kg += float(o.get("kg", 0.0))
	if kg > float(carga.get("pesoMax", 0.0)) + 1e-6:
		return {"ok": false, "motivo": "bodega_sin_peso"}
	var otras: Array = []
	for o in en_bodega:
		if str(o.get("id", "")) == str(caja.get("id", "")):
			continue
		var u: Dictionary = o.get("ubicacion", {})
		otras.append({"o": o, "r": aabb(medidas.call(str(o.get("talla", "M"))), float(u.get("x", 0.0)),
			float(u.get("y", 0.0)), float(u.get("z", 0.0)), cuarto_de(float(u.get("giro", 0.0))))})
	var pisadas: Array = otras.filter(func(k): return _solapan_planta(base, k["r"]))
	var y := SUELO
	for k in pisadas:
		y = maxf(y, k["r"]["max"].y)
	y = round(y * 1000.0) / 1000.0
	var r := aabb(m, x, y, z, cuarto)
	if r["max"].y > SUELO + float(zona.get("alto", 3.0)) + 0.02:
		return {"ok": false, "motivo": "no_cabe_de_alto", "y": y, "cuarto": cuarto}
	var apoyos: Array = pisadas.filter(func(k): return absf(k["r"]["max"].y - y) < 0.02)
	if y > SUELO + 0.001:
		var area: float = (r["max"].x - r["min"].x) * (r["max"].z - r["min"].z)
		var apoyo := 0.0
		for k in apoyos:
			apoyo += _area_comun(r, k["r"])
		if apoyo < area * APOYO_MINIMO - 1e-6:
			return {"ok": false, "motivo": "mal_apoyada", "y": y, "cuarto": cuarto}
		for k in apoyos:
			if str(k["o"].get("categoria", "")) == "fragil":
				return {"ok": false, "motivo": "sobre_fragil", "y": y, "cuarto": cuarto}
		for k in apoyos:
			var total := float(caja.get("kg", 0.0))
			for s in otras:
				if s == k:
					continue
				if s["r"]["min"].y >= k["r"]["max"].y - 0.02 and _solapan_planta(s["r"], k["r"]):
					total += float(s["o"].get("kg", 0.0))
			if total > CARGA_MAXIMA * float(k["o"].get("kg", 0.0)) + 1e-6:
				return {"ok": false, "motivo": "aplastaria", "y": y, "cuarto": cuarto}
	return {"ok": true, "motivo": "", "y": y, "cuarto": cuarto, "zona": str(zona.get("tipo", "bodega"))}


# El anclaje mas cercano a (x, z): [x, z, distancia], o vacio.
static func anclaje_cercano(carga: Dictionary, x: float, z: float) -> Array:
	var mejor: Array = []
	for a in carga.get("anclajes", []):
		var d := Vector2(float(a[0]) - x, float(a[1]) - z).length()
		if mejor.is_empty() or d < float(mejor[2]):
			mejor = [float(a[0]), float(a[1]), d]
	return mejor
